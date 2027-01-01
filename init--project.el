;;; -*- lexical-binding: t; byte-compile-warnings: (not docstrings docstrings-wide) -*-

;;; ===
;;; ===================================
;;; ===== PROJECT AND PROJECTILE ===== 
;;; ==================================

(my-init--with-duration-measured-section
 t
 "Project and Projectile A (projectile)"

 ;; if a newly created .projectile file is not recognized,
 ;; try discovering the project explicitly:
 ;;        M-x projectile-discover-projects-in-directory
 
 (use-package projectile
   ;; projectile = project interaction library for Emacs 
   ;; requires emacs-24.3, pkg-info-0.4
   :defer nil
   ;; :requires ivy
   ;; :commands (projectile-dired my-init--counsel-projectile-switch-project-action-dired)
   :config
   (my-init--message-package-loaded "projectile")
   ;; (global-set-key (kbd "C-c p h") #'hydra-project/body)
   (bind-key "h" #'hydra-project/body projectile-command-map)

   (defun my-init--counsel-projectile-switch-project-action-dired (project)
     "Open ‘dired’ at the root of the project."
     (require 'counsel-projectile)
     (let ((projectile-switch-project-action
            (lambda ()
              (projectile-dired))))
       (counsel-projectile-switch-project-by-name project)))
   
   (setq projectile-completion-system 'ivy)
   (setq projectile-indexing-method 'native)
   (setq projectile-enable-caching 'persistent) ; since projectile 2.9.0, t = in-memory only (lost at restart)
   (setq projectile-auto-update-cache nil) ; to avoid intempestive index refreshing
   (setq projectile-file-exists-remote-cache-expire nil) ; idem
   (setq projectile-files-cache-expire nil)              ; idem
   ;; (add-to-list 'projectile-globally-ignored-files "*.el~") ;; en fait, à mettre dans .gitignore --

   ;; Native indexing walks the tree in Emacs Lisp: ~43 s for ~20k files
   ;; on Windows (whole Dropbox).  For projects that are NOT under a VCS,
   ;; use ripgrep (hybrid indexing: rg lists the files, honouring each
   ;; nested repo's .gitignore, then projectile applies its own ignore
   ;; rules incl. .projectile) => ~1 s.  Git projects keep native
   ;; indexing, so gitignored files (e.g. personal--*.el) stay findable.
   ;; Works on Windows and Linux; falls back to native if rg is absent.
   (defvar *my-init--projectile-rg-program* (executable-find "rg")
     "Path to ripgrep, used to index non-VCS projectile projects.")
   (unless (my-init--file-exists-p *my-init--projectile-rg-program*)
     (my-init--warning "ripgrep (rg) not found: non-VCS projectile projects will use slow native indexing"))
   (defun my-init--projectile-project-files-via-rg (orig-fun project-root)
     "Around advice for `projectile-project-files' (ORIG-FUN, PROJECT-ROOT).
Index non-VCS projects with ripgrep (hybrid method) when rg is available."
     (if (and (my-init--file-exists-p *my-init--projectile-rg-program*)
              (eq (projectile-project-vcs project-root) 'none))
         (let ((projectile-indexing-method 'hybrid)
               ;; --path-separator /: rg.exe prints backslashes on Windows,
               ;; which .projectile rules (written with /) would not match
               (projectile-generic-command
                (concat (shell-quote-argument *my-init--projectile-rg-program*)
                        " --files --hidden --null --path-separator / -g !.git/")))
           (funcall orig-fun project-root))
       (funcall orig-fun project-root)))
   (advice-add 'projectile-project-files :around #'my-init--projectile-project-files-via-rg)

   (define-key projectile-mode-map (kbd "C-c p") 'projectile-command-map)
   (projectile-mode 1)) ; end of use-package

 ) ; end of init section

(my-init--with-duration-measured-section 
 t
 "Project and Projectile B (counsel-projectile)"

 (use-package counsel-projectile
   ;; requires counsel-0.10.0, projectile-0.14.0
   :after (projectile)
   ;; :requires (projectile)
   ;; :commands (my-init--counsel-projectile-switch-project-action-dired counsel-projectile-switch-project-by-name)
   ;; :requires (projectile)
   :config

   (my-init--message-package-loaded "counsel-projectile")

   (counsel-projectile-mode)

   ;; for C-c p p, addition of "open dired at the root of the project"
   
   (counsel-projectile-modify-action
    'counsel-projectile-switch-project-action
    '((add ("." my-init--counsel-projectile-switch-project-action-dired
            "open ‘dired’ at the root of the project")
           1)))
   ;; see https://github.com/ericdanan/counsel-projectile/issues/58

   ;; for C-c p f, addition of "open dired for the directory of the file"
   (defun my-init--counsel-projectile-find-file-action-dired (file)
     "Open dired on the directory of FILE, with cursor on FILE.
FILE is relative to the project root.
`dired' reuses an existing buffer without refreshing it, so a recently
created file may be missing from the listing: in that case, refresh and
try again."
     (let ((full-path (projectile-expand-root file)))
       (dired (file-name-directory full-path))
       (unless (dired-goto-file full-path)
         (revert-buffer)
         (unless (dired-goto-file full-path)
           (my-init--message2 "File not found in dired: %s" full-path)))))
   (counsel-projectile-modify-action
    'counsel-projectile-find-file-action
    '((add ("d" my-init--counsel-projectile-find-file-action-dired
            "open in dired")
           1)))) ; end of use-package
 
 ;; problem: counsel-projectile-find-dir and counsel-projectile-find-file
 ;; systematically regenerate cache: `projectile-maybe-invalidate-cache'
 ;; also invalidates whenever .projectile is newer than the cache (and
 ;; Dropbox sync touches its mtime).
 ;; to avoid this behaviour, we override these functions so that only an
 ;; explicit prefix argument (C-u C-c p f / C-u C-c p d) rebuilds the cache:
 (with-eval-after-load 'counsel-projectile
   (defun counsel-projectile-find-dir (&optional arg)
     "Browse directories in project."
     (interactive "P")
     (if (and (eq projectile-require-project-root 'prompt)
              (not (projectile-project-p)))
         (counsel-projectile-find-dir-action-switch-project)
       (when arg (projectile-invalidate-cache nil))
       (ivy-read (projectile-prepend-project-name "Find dir: ")
                 (counsel-projectile--project-directories)
                 :require-match t
                 :sort counsel-projectile-sort-directories
                 :action counsel-projectile-find-dir-action
                 :caller 'counsel-projectile-find-dir))) ; end of defun
   (defun counsel-projectile-find-file (&optional arg dwim)
     "Jump to a file in the current project."
     (interactive "P")
     (if (and (eq projectile-require-project-root 'prompt)
              (not (projectile-project-p)))
         (counsel-projectile-find-file-action-switch-project)
       (when arg (projectile-invalidate-cache nil))
       (let* ((project-files (projectile-current-project-files))
              (files (and dwim (projectile-select-files project-files))))
         (ivy-read (projectile-prepend-project-name "Find file: ")
                   (or files project-files)
                   :matcher #'counsel-projectile--find-file-matcher
                   :require-match t
                   :sort counsel-projectile-sort-files
                   :action counsel-projectile-find-file-action
                   :caller 'counsel-projectile-find-file)))) ; end of defun
   ) ; end of with-eval-after-load
 ) ; end of init section

(my-init--with-duration-measured-section
 t
 "Project and Projectile C (filetags)"

 ;; filetags

 (defun my-init--filetags-of-current-buffer ()
   "Return the list of tags of the first #+FILETAGS line, outside blocks.
The text is read directly: `org-collect-keywords' needs a buffer in org-mode,
which is slow to set up for hundreds of files."
   (let ((case-fold-search t)
         (tags nil))
     (goto-char (point-min))
     (while (and (null tags)
                 (re-search-forward
                  "^[ \t]*#\\+\\(?:begin_\\([^ \t\n]+\\)\\|filetags:[ \t]*\\(.*\\)\\)" nil t))
       (let ((block (match-string 1)))
         (if block
             ;; skip the block, if it is closed:
             (re-search-forward (concat "^[ \t]*#\\+end_" (regexp-quote block) "[ \t]*$") nil t)
           (setq tags (split-string (match-string 2))))))
     tags))

 (defun my-init--org-files-and-filetags-in-project ()
   "Return an alist of the org files of current project having filetags.
Each element is (FILE . LIST-OF-TAGS), where FILE is relative to project root."
   (let ((org-files (cl-remove-if-not (lambda (file1) (string-suffix-p ".org" file1))
                                      (projectile-current-project-files))))
     (message "Looking for filetags within %s org files of current project..." (length org-files))
     (with-temp-buffer
       (cl-loop for file1 in org-files
                for file11 = (projectile-expand-root file1)
                for tags = (when (file-exists-p file11)
                             (erase-buffer)
                             (insert-file-contents file11)
                             (my-init--filetags-of-current-buffer))
                when tags
                collect (cons file1 tags)))))

 (defun my-init--count-filetags (files-and-tags)
   "Return an alist (TAG . NUMBER OF OCCURRENCES) from FILES-AND-TAGS.
FILES-AND-TAGS comes from `my-init--org-files-and-filetags-in-project'."
   (let ((tags-alist '()))
     (cl-loop for (_file . tags) in files-and-tags
              do (dolist (tag0 tags)
                   (if (assoc tag0 tags-alist)
                       (cl-incf (cdr (assoc tag0 tags-alist)))
                     (push (cons tag0 1) tags-alist))))
     tags-alist))

 (defun my/list-all-filetags-in-project ()
   "Open a new buffer, and list inside all filetags in current project."
   (interactive)
   (if (and (eq projectile-require-project-root 'prompt)
            (not (projectile-project-p)))

       (counsel-projectile-switch-project 'my/list-all-filetags-in-project)

     (let ((tags-alist (my-init--count-filetags (my-init--org-files-and-filetags-in-project))))
       (switch-to-buffer (generate-new-buffer "*All tags in project*"))
       (insert "All tags in project:")
       (newline)
       (insert "--------------------")
       (newline)
       (when (null tags-alist)
         (insert "None.")
         (newline))
       (cl-loop for tag0 in tags-alist
                do (progn (insert (car tag0) " (" (number-to-string (cdr tag0)) ")")
                          (newline)))))) ; end of defun

 (defun my/find-file-with-given-filetag ()
   "Ask the user for (i) tag(s) with available project tags,
                    (ii) desired output : ivy or dired
 and propose all org files contaning this/these tag(s) in its #+FILETAGS, 
    (i) either with ivy, in order the user to choose and open one,
    (ii) or as a dired buffer."
   (interactive)
   (if (and (eq projectile-require-project-root 'prompt)
            (not (projectile-project-p)))

       (counsel-projectile-switch-project 'my/find-file-with-given-filetag)

     (let* ((tags-string "")
            (output-type "")
            (files-and-tags (my-init--org-files-and-filetags-in-project))
            (all-tags (mapcar #'car (my-init--count-filetags files-and-tags))))

       (when (null all-tags)
         (error "No filetag found in current project."))

       (ivy-read "Filetag: " all-tags
                 :action (lambda (f) (setq tags-string f))
                 :require-match t)

       (ivy-read "Output as: " '("dired" "ivy")
                 :action (lambda (f) (setq output-type f))
                 :require-match t)

       (let* ((tags-list0 (split-string tags-string " "))
              (matching-files
               (cl-loop for (file1 . tags) in files-and-tags
                        when (cl-subsetp tags-list0 tags :test #'string=)
                        collect file1)))

         (cond ((null matching-files)
                (message "No file with filetag(s) '%s' found in project '%s'." tags-string (projectile-project-name)))

               ((equal output-type "ivy")
                (ivy-read (projectile-prepend-project-name (format "Find file containing filetags '%s': " tags-string))
                          matching-files
                          :matcher #'counsel-projectile--find-file-matcher
                          :require-match t
                          :sort counsel-projectile-sort-files
                          :action counsel-projectile-find-file-action
                          :caller 'my/find-file-with-given-filetag))

               ((equal output-type "dired")
                (dired (cons "Results"
                             (cl-loop for file0 in matching-files
                                      collect (format "%s%s" (projectile-project-root) file0)))))

               (t (error "Output type not recognized: %s" output-type))))))) ; end of defun


 ;; hydra:
 
 (defhydra hydra-project (:exit t :hint nil)
   "
^Project hydra:
^--------------
Projectile:
(M-o dans liste du mini-buffer)
- C-c p i    invalidate cache
- C-c p p    choose project
- C-c p m    projectile commander
- C-c p C-h  all keybindings 
- C-c p a    toggle among extensions (à configurer ?)
- C-c p b    project buffers open
- C-c p o    multi-occur ; mais uniquement sur les buffers ouverts
- C-c p D    open root in dired (idem C-p p modifié)
- C-c p e    recently-visited project file (not enabled?)
- C-c p ESC  switch to the most recently selected Projectile buffer.
- [a] list of projets (~/.emacs.d/projectile-bookmarks.eld)

Find:
- C-c p d
- C-c p f

Git : C-x g to access the status buffer

FILETAGS:
- [t]: my/find-file-with-given-filetag
- [l]: my/list-all-filetags-in-project

Grep :
- with ag: C-c p s a [then C-c to to show in another window]
           M-x projectile-ag (show in another window)
           a[g] / grep in projectile project (pb encoding ?)
- with ripgrep: C-c p s r [then C-c o to show in another window]
                M-x projectile-ripgrep [does not seem to work]
- projectile-[p]t (M-x projectile-pt) (Windows only)
- my projectile [s]earch (pb accents)
- [x]ah / grep in projectile project
- C-c p s g  (grep)
- C-c p s s  (projectile-search)

Search & replace:
- C-c p r : search and replace (Y to approve all)"
   ("a" (lambda () (interactive) (find-file "~/.emacs.d/projectile-bookmarks.eld")))
   ("g" #'my/ag-grep-in-projectile-project)
   ("l" #'my/list-all-filetags-in-project)
   ("p" (if *my-init--windows-p*
            (call-interactively #'projectile-pt)
          (user-error "projectile-pt is only available on Windows")))
   ("s" #'my/projectile-search)
   ("t" #'my/find-file-with-given-filetag)
   ("x" #'xah-grep-in-projectile-project)) ; end of hydra

 ) ; end of init section


;;; ===
;;; ================
;;; ===== FIND =====
;;; ================

(my-init--with-duration-measured-section 
 t
 "Find"

;;; === (1) in a project : projectile

;;; === (2) in a directory, native
 
 (defun my-init--dired-files-matching (regexp files command)
   "Show in dired the FILES matching REGEXP, intertwined with their directories.
FILES are absolute; any directory among them is ignored.
COMMAND is the name of the calling command, for display."
   (let ((matching-files
          ;; name first: checking the disk is slow
          (cl-remove-if-not (lambda (filename)
                              (and (string-match-p regexp filename)
                                   (not (file-directory-p filename))))
                            files)))
     (if (null matching-files)
         (message "No file found (%s)." command)
       (dired (cons (format "Results (%s):" command)
                    (my--insert-directories-in-file-list matching-files))))))

 (defun my/find1 ()
   "Find in current dired directory with native Emacs tools, output as buffer."
   (interactive)
   (unless (derived-mode-p 'dired-mode)
     (error "Trying to perform a my/find1 when not in dired-mode."))
   (my-init--dired-files-matching
    (read-string "Regex: " "")
    (directory-files-recursively default-directory "" nil)
    "my/find1"))

;;; === (3) dans un répertoire avec projectile :

 (defun my/find2 ()
   "Find in current dired directory with projectile."
   (interactive)
   (unless (derived-mode-p 'dired-mode)
     (error "Trying to perform a my/find2 when not in dired-mode."))
   (let* ((directory default-directory)
          (file (projectile-completing-read
                 "Find file in current directory: "
                 (projectile-dir-files directory))))
     (find-file (expand-file-name file directory)))) ; end of defun

;;; === (4) dans un répertoire avec projectile, sortie sous forme de buffer

 (defun my/find3 ()
   "Find in current dired directory with projectile, output as buffer."
   (interactive)
   (unless (derived-mode-p 'dired-mode)
     (error "Trying to perform a my/find3 when not in dired-mode."))
   (my-init--dired-files-matching
    (read-string "Regex: " "")
    (mapcar (lambda (filename) (concat default-directory filename))
            (projectile-dir-files default-directory))
    "my/find3"))

 ) ; end of init section


;;; ===
;;; ================
;;; ===== GREP =====
;;; ================

(my-init--with-duration-measured-section 
 t
 "Grep"

 ;; my projectile search:

 (defun my/projectile-search (&optional arg)
   "Search a regexp in the files of the project, one match after the other.
With prefix argument ARG, ask for the directory to search in."
   (interactive "P")
   (let* ((directory (if arg
                         (file-name-as-directory
                          (read-directory-name "Search in directory: "))
                       (projectile-acquire-root)))
          (regexp (read-string "Regexp: "))
          (files (projectile-files-with-string regexp directory))
          (case-fold 'default)
          (count 0))
     (fileloop-initialize
      files
      (lambda ()
        (let ((case-fold-search (fileloop--case-fold regexp case-fold)))
          (re-search-forward regexp nil t)))
      (lambda ()
        (let ((case-fold-search (fileloop--case-fold regexp case-fold)))
          ;; (re-search-forward regexp nil t)
          (setq count (+ count 1))
          (when (string= "" (read-string (format "%s already found - go to next? (enter) " count)))
            (fileloop-continue)
            ))))
     (fileloop-continue))) ; end of defun
 ;; lexical needed?
 ;; problem with accents in path?
 
 ;; projectile-pt (platinum):

 (when *my-init--windows-p*
   (if (my-init--directory-exists-p *pt-directory*)
       (my-init--add-to-path-and-exec-path "pt" *pt-directory*)
     (my-init--warning "!! *pt-directory* is nil or does not exist: %s" *pt-directory*)))
 
 (use-package pt
   :commands (my/pt-grep-in-current-dired-directory projectile-pt)
   :config (my-init--message-package-loaded "pt")

   (defun my/pt-grep-in-current-dired-directory ()
     ""
     (interactive)
     (pt-regexp-file-pattern
      (read-string "Searched string (regex): ")
      default-directory
      (read-string "Files: " "org|el|sql|txt")))) ; end of use-package

 ;; ag (silver):

 (when *my-init--windows-p*
   (if (my-init--directory-exists-p *ag-directory*)
       (my-init--add-to-path-and-exec-path "ag" *ag-directory*)
     (my-init--warning "!! *ag-directory* is nil or does not exist: %s" *ag-directory*)))

 (use-package ag
   :commands (my/ag-grep-in-current-dired-directory my/ag-grep-in-projectile-project)
   :config
   (my-init--message-package-loaded "ag")

   (defun my/ag-grep-in-current-dired-directory ()
     ""
     (interactive)
     (ag
      (read-string "Search string: ")
      default-directory)
     (other-window 1)
     (let ((buffer-read-only nil)
           (text (buffer-substring (point-min) (point-max))))
       (delete-region (point-min) (point-max))
       (insert (decode-coding-string (encode-coding-string text 'utf-8-dos) 'latin-1))))
   
   (defun my/ag-grep-in-projectile-project ()
     ""
     (interactive)
     (ag
      (read-string "Search string: ")
      (projectile-acquire-root))
     (other-window 1)
     (revert-buffer-with-coding-system 'latin-1 t))) ; end of use-package

 ;; xah:

 (if (my-init--file-exists-p *xah-find-file*)
     (load-file *xah-find-file*)
   (my-init--warning "!! *xah-find-file* is nil or does not exist: %s" *xah-find-file*))

 ;; xah-find walks files with `directory-files-recursively' and reads each
 ;; match, so Emacs lock files (.#foo, a dangling symlink to
 ;; "user@host.pid:boot-time") are picked up by any regex ending in the real
 ;; extension, and reading one aborts the whole search with
 ;; "Opening input file: Invalid argument". Ignore them, plus auto-save files.
 (when (boundp 'xah-find-dir-ignore-regex-list)
   (setq xah-find-dir-ignore-regex-list
         (vconcat xah-find-dir-ignore-regex-list ["/\\.#" "/#[^/]*#$"])))

 (defun my-init--xah-find-unreadable-p (path)
   "Return non-nil when PATH cannot be read, so xah-find skips it.
xah-find reads every file it collects and has no error handling, so a
single unreadable entry aborts the whole search.  This happens with lock
files written by an Emacs running in the other environment (a WSL symlink
is an NTFS reparse point that Windows Emacs cannot follow, and reading it
signals \"Opening input file: Invalid argument\"), and more generally with
dangling symlinks and permission-denied files."
   (not (file-readable-p path)))

 (when (fboundp 'xah-find--ignore-dir-p)
   (advice-add 'xah-find--ignore-dir-p :before-until
               #'my-init--xah-find-unreadable-p))

 (defun my-init--xah-grep (directory)
   "Ask for a string and a file pattern, and search DIRECTORY with xah-find."
   (xah-find-text
    (read-string "Searched string: ")
    directory
    (read-string "Files: " "[.*]\\(c\\|el\\|lisp\\|md\\|org\\|py\\|sql\\|txt\\)$")
    nil t))

 (defun xah-grep-in-current-dired-directory ()
   "Search a string in the files of current directory, with xah-find."
   (interactive)
   (my-init--xah-grep default-directory))

 (defun xah-grep-in-projectile-project ()
   "Search a string in the files of current project, with xah-find."
   (interactive)
   (my-init--xah-grep (projectile-acquire-root)))

 ;; (use-package xah-find
 ;;   :commands (xah-grep-in-projectile-project xah-grep-in-current-dired-directory) ; to defer
 ;;   :config
 ;;   (my-init--message-package-loaded "xah-find"))

 ;;  Install ripgrep & add to path
 ;; -
 ;; 1) winget install BurntSushi.ripgrep.MSVC 
 ;; 2) relancer shell
 ;; 3) ~rg --version~

 (if (>= emacs-major-version 28)
     (use-package rg
       :commands (projectile-ripgrep)
       :config
       (my-init--message-package-loaded "rg"))
   (my-init--warning "Could not use package rg since emacs version is not >= 28"))
 
 ) ; end of init section



;;; end of init--project.el
