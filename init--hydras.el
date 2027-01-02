;;; -*- lexical-binding: t; byte-compile-warnings: (not docstrings docstrings-wide) -*-


;;; ===
;;; ============================
;;; === THREE GENERAL HYDRAS ===
;;; ============================

(my-init--with-duration-measured-section 
 t
 "Three general hydras"

 ;; (0) Personal directories hydra, called from the general hydra

 (defun my/personal-directories-hydra ()
   "Launch a hydra which opens personal directories in dired.
The directories come from `*my-init--personal-directories*'.  The hydra is
built at each call, so that a change of this list is immediately visible."
   (interactive)
   (unless *my-init--personal-directories*
     (user-error "`*my-init--personal-directories*' is not set (check personal--directories-and-files-and-constants.el)"))
   (eval
    `(defhydra hydra-personal-directories (:exit t :columns 3)
       "Personal directories"
       ,@(mapcar (lambda (entry)
                   (pcase-let ((`(,key ,name ,directory) entry))
                     `(,key (my-init--dired-open-directory-if-valid ,name ,directory) ,name)))
                 *my-init--personal-directories*))
    t)
   (funcall 'hydra-personal-directories/body))

 ;; (1) General hydra

 (defhydra hydra-general (:exit t :hint nil)
   "
^General hydra:
^---------------
Go: [d]: open downloads directory           | [e]: open en-cours (on-going) directory
    [x]: open Dropbox directory in dired   | [m]: ielm
    [l]: local-repos
Speedbar: M-x speedbar (b/f = buffers/files, U to go up, SPC)
Recent files : C-x C-r | recent directories : C-u C-x C-r | frequent files with function keys
Frame: C-x 5 c to clone current frame in another | C-x 5 2 or 'M-x make-frame' for new frame | C-x 5 0 to close frame
Window: C-x + to equalize windows | C-x - to swap | C-c LEFT: previous layout (again to go further back), C-c RIGHT: latest one
Tabs: C-x t 2 for new tab | M-x tab-bar-rename-tab | C-x t RET to switch | C-x t 0 to close
Buffers: [f]: (from) open dired buffer corresponding to Windows path copied to clipboard
         C-x 3 | C-x o                      C-l to center buffer
         C-x C-j: dired-jump (dired-x) | C-x C-h: kill buffer and dired jump, cursor on the file
         C-x LEFT et C-x RIGHT to cycle among buffers
         C-h e displays *Messages* buffer      |||   C-x C-b then d and x to close some
         my/kill-all-buffers-except-stars
Find and grep --> dired hydra (current directory: [r]) or Project hydra (C-c p h, whole project: [s] or C-c p s r)
Mini-buffer : C-q C-j to go to a new line | ivy : C-M-j to force
Print: [o]: print buffer (or region) on default printer, rendered (org, md) | [O]: same as raw text | C-u o/O: choose printer or PDF preview
Text: [k]: show kill ring (xah-show-kill-ring) | To search and insert Unicode: C-x 8 RET or M-x counsel-unicode-char
      M-LEFT et M-RIGHT to move by word (except in org-mode : C-LEFT et C-RIGHT) | C-DEL (M-d) et C-BACKSPACE (M-DEL) to delete words
      C-c C-SPACE ace jump         | M-< ou M-> [shift] to go to beginning/end of buffer
      search in file: C-s or M-x occur [ C-u C-s for native search ] ||| M-x replace-regexp (example: ^abc.*$)
      get rid of strange highlighting: Alt-'mouse left clic' | problem read-only : M-x read-only-mode
      insert the text of a screenshot which is in the clipboard (OCR): M-x my/insert-ocr-clipboard
Repeat: M-x M-p RET: last M-x command (M-p again to go further back; kept across sessions) | C-x z: last command, even launched by a key (then z, z...)
        C-x M-:: last command which asked something, with its answers     History of commands: C-h l
Macros : F3 and F4 | M-x kmacro-name-last-macro gives a name to the last defined macro | M-x insert-kbd-macro inserts its definition at point
         repeat macro until error (M-0 C-x e) = my/repeat-macro-until-error | register store C-x C-k x r (kmacro-to-register) | call C-x r j r
Packages: [p]: list packages | M-x package-install
Tests: ERT [t]ests associated with init files (my/launch-tests)
Other hydras: [A]ppearance, [F]onts, [T]hemes, [H]elp & documentation, [M]ode-dependent (C-c d), [P]roject (C-c p h), pe[R]sonal directories, [W]indows or Linux (C-c w), [I]=professional, [S]hells
Undo : C-j to cut undo chain?
"
   ("d" #'my/open-downloads-directory-in-dired) ; ?
   ("e" #'my/open-ongoing-directory-in-dired)
   ("f" #'my/dired-open-path-in-clipboard)
   ("k" #'xah-show-kill-ring)
   ("l" #'my/open-local-repos-directory-in-dired)
   ("m" #'ielm)
   ("o" #'my/print-buffer)
   ("O" #'my/print-buffer-as-raw-text)
   ("p" #'package-list-packages) 
   ("t" #'my/launch-tests)
   ("x" #'my/open-dropbox-directory-in-dired)
   ;; --
   ("A" #'hydra-appearance/body)
   ("F" #'my/generate-personal-font-buffer)
   ("H" #'hydra-help/body)
   ("I" #'hydra-professional/body)
   ("M" #'context-hydra-launcher)
   ("P" #'hydra-project/body)
   ("R" #'my/personal-directories-hydra)
   ("S" #'hydra-shells/body)
   ("T" #'my/generate-personal-theme-buffer)
   ("W" (cond ((fboundp 'hydra-windows-executables/body) (hydra-windows-executables/body))
              ((fboundp 'hydra-linux-apps/body) (hydra-linux-apps/body))
              (t (user-error "No applications hydra available on this platform")))))

 (global-set-key (kbd "C-c g") #'hydra-general/body)

 ;; (2) no-specific-hydra hydra

 (defhydra hydra-no-specific-hydra (:exit t :hint nil) ;  :columns 1)
   "
^No hydra associated with this mode
"
   )

 ;; (3) mode-dependent hydra launcher

 (defun context-hydra-launcher ()
   "Launch hydra according to context."
   (interactive)
   (cond
    ((eql major-mode 'c-mode) (hydra-c/body))
    ((eql major-mode 'c-ts-mode) (hydra-c/body))
    ((eql major-mode 'c++-mode) (hydra-cpp/body))
    ((eql major-mode 'c++-ts-mode) (hydra-cpp/body))
    ((eql major-mode 'calc-mode) (hydra-calc/body))
    ((eql major-mode 'compilation-mode) (hydra-compilation/body))
    ((eql major-mode 'csv-mode) (hydra-csv/body))
    ((eql major-mode 'dired-mode)
    (pcase (my-init--dired-project-type)
      ('c (hydra-dired-c/body))
      ('common-lisp (hydra-dired-cl/body))
      (_ (hydra-dired/body))))
    ((eql major-mode 'doc-view-mode) (hydra-docview/body))
    ((eql major-mode 'eat-mode) (hydra-eat/body))
    ((eql major-mode 'emacs-lisp-mode) (hydra-emacs-lisp/body))
    ((eql major-mode 'ghostel-mode) (hydra-ghostel/body))
    ((eql major-mode 'gnuplot-mode) (hydra-gnuplot/body))
    ((eql major-mode 'inferior-emacs-lisp-mode) (hydra-ielm/body)) ; M-x ielm
    ((memq major-mode '(latex-mode LaTeX-mode)) (hydra-latex/body)) ; LaTeX-mode: AUCTeX
    ((eql major-mode 'lisp-mode) (hydra-common-lisp/body))
    ((eql major-mode 'magit-diff-mode) (hydra-magit-diff/body))
    ((eql major-mode 'magit-status-mode) (hydra-magit-status/body))
    ((eql major-mode 'markdown-mode) (hydra-markdown/body))
    ((eql major-mode 'nov-mode) (hydra-nov/body))
    ((eql major-mode 'org-mode) (hydra-org-mode/body))
    ((memq major-mode '(plain-tex-mode plain-TeX-mode)) (hydra-tex/body)) ; plain-TeX-mode: AUCTeX
    ((eql major-mode 'powerlanguage-mode) (hydra-powerlanguage/body))
    ((eql major-mode 'python-mode) (hydra-python/body))
    ((eql major-mode 'sldb-mode) (hydra-sldb/body))
    ((eql major-mode 'slime-repl-mode) (hydra-slime-repl/body))
    ((eql major-mode 'ses-mode) (hydra-ses/body))
    ((eql major-mode 'sql-mode) (hydra-sql/body))
    ((eql major-mode 'tex-mode) (hydra-latex/body))
    (t (hydra-no-specific-hydra/body))))
 ;; Inspired by https://dfeich.github.io/www/org-mode/emacs/2018/05/10/context-hydra.html

 (global-set-key (kbd "C-c d") #'context-hydra-launcher)
 
 ) ; end of init section



;;; end of init--hydras.el
