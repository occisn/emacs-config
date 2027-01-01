;;; -*- lexical-binding: t; byte-compile-warnings: (not docstrings docstrings-wide) -*-

;;; ===
;;; ==================
;;; ===== MACROS =====
;;; ==================

(my-init--with-duration-measured-section 
 t
 "Macros"

 (defmacro aprogn (&rest body)
   "Anaphoric progn.
(v1, available in occisn/elisp-utils GitHub repository)"
   `(let*
        ,@(cl-loop for remaining-clauses on body
                   until (<= (length remaining-clauses) 1)
                   collect `(it ,(car remaining-clauses)) into bindings
                   finally (return (list bindings (car remaining-clauses))))))

 (defmacro amapcar (form list)
   "Anaphoric mapcar.
(v1, available in occisn/elisp-utils GitHub repository)"
   `(mapcar (lambda (it) ,form) ,list))

 (defmacro awhen (test &rest body)
   "Anaphoric when.
(v1, available in occisn/elisp-utils GitHub repository)"
   `(let ((it ,test))
      (when it ,@body)))

 (defmacro aif (test clause1 clause2)
   "Anaphoric if.
(v1, available in occisn/elisp-utils GitHub repository)"
   `(let ((it ,test))
      (if it ,clause1 ,clause2)))) ; end of init section


;;; ===
;;; ==================================================
;;; === UTILS: UTILITIES FOR ENVIRONMENT VARIABLES ===
;;; ==================================================

(my-init--with-duration-measured-section 
 t
 "Utilities for environment variables"

 ;; About PATH et exec-path:
 ;; https://emacs.stackexchange.com/questions/27326/gui-emacs-sets-the-exec-path-only-from-windows-environment-variable-but-not-from

 (defun my/add-to-environment-variable (envt-variable-name prog-name directory)
   "Add DIRECTORY corresponding to PROG-NAME to environment variable ENVT-VARIABLE-NAME. DIRECTORY may have a final slash.
(v1, available in occisn/emacs-utils GitHub repository) + messages"
   (let ((envt-variable-content (getenv envt-variable-name)))
     (if (cl-search directory envt-variable-content)
         (my-init--message2 "No need to add %s to %s environment variable since already in: %s" prog-name envt-variable-name directory)
       (setenv envt-variable-name (concat directory (if *my-init--windows-p* ";" ":") envt-variable-content))
       (my-init--message2 "%s is added to %s environment variable." prog-name envt-variable-name))))

 (defun my-init--add-to-path (prog-name directory)
   "Add DIRECTORY corresponding to PROG-NAME to 'PATH' environment variable.
DIRECTORY may have a final slash"
   (my/add-to-environment-variable "PATH" prog-name directory))

 (defun my-init--add-to-exec-path (prog-name directory)
   "Add DIRECTORY corresponding to PROG-NAME to exec-path."
   (if (member directory exec-path)
       (my-init--message2 "No need to add %s to exec-path since already in: %s" prog-name directory)
     (add-to-list 'exec-path directory)
     (my-init--message2 "%s is added to exec-path." prog-name)))

 (defun my-init--add-to-path-and-exec-path (prog-name directory)
   "Add DIRECTORY corresponding to PROG-NAME to 'PATH' and exec-path.
DIRECTORY may have a final slash"
   (my-init--add-to-path prog-name directory)
   (my-init--add-to-exec-path prog-name directory))) ; end of init section


;;; ===
;;; ====================================
;;; === UTILS: UTILITIES FOR WINDOWS ===
;;; ====================================

(my-init--with-duration-measured-section 
 t
 "Utilities for Windows"

 (when *my-init--windows-p*
   (defun my-init--open-windows-executable (exe-name exe-path)
     "Open Windows executable EXE-NAME located at EXE-PATH.
First check that the path is correct."
     (unless (my-init--file-exists-p exe-path)
       (error (concat "Impossible to open " exe-name " from Emacs, since no path is known")))
     (message (concat "Opening " exe-name " from Emacs"))
     (call-process-shell-command exe-path nil 0)))

 (defun my-init--open-with-external-program (program-name build-cmd-fn)
   "Open the current file or dired marked files in external program named PROGRAM-NAME (this name is just used for messages).
BUILD-CMD-FN is a function which accepts a file name as argument, and returns the command to be executed.
Inspiration: http://ergoemacs.org/emacs/emacs_dired_open_file_in_ext_apps.html "
   (let* ((file-list
           (if (eq major-mode 'dired-mode)
               (dired-get-marked-files)
             (list (buffer-file-name))))
          (do-it-p (if (<= (length file-list) 5)
                       t
                     (y-or-n-p "Open more than 5 files? "))))
     (when do-it-p
       (if (= (length file-list) 1)
           (message "Open %S with %s" (file-name-nondirectory (car file-list)) program-name)
         (message "Open %S with %s" (mapcar #'file-name-nondirectory file-list) program-name))
       (mapc
        (lambda (fpath)
          (let* ((cmd (funcall build-cmd-fn fpath)))
            (call-process-shell-command cmd nil 0)))
        file-list))))

 (defun my-init--single-marked-file (action)
   "Return the only marked file in dired, or else the file on current line.
ACTION says what is attempted, for error messages (for instance: \"unzip\")."
   (unless (derived-mode-p 'dired-mode)
     (error "Trying to %s when not in dired-mode." action))
   (let ((files-list (dired-get-marked-files)))
     (when (> (length files-list) 1)
       (error "Trying to %s with several files selected." action))
     (car files-list)))

 (defun my-init--quote-for-shell (name)
   "Return NAME quoted for a shell command.
On Linux, double quotes are not enough: $ or ` would still be interpreted."
   (if *my-init--windows-p*
       (concat "\"" name "\"")
     (shell-quote-argument name)))

 (defun my-init--run-shell-command-in-dired (cmd action)
   "Run shell command CMD, refresh current dired buffer, and return the exit code.
If CMD fails, show its messages in a window and raise an error.
ACTION says what is attempted, for the error message (for instance: \"unzip\")."
   (let* ((buffer (get-buffer-create "*my command output*"))
          (status (progn
                    (with-current-buffer buffer
                      (setq buffer-read-only nil)
                      (erase-buffer))
                    (call-process-shell-command cmd nil buffer)))
          (output (with-current-buffer buffer (string-trim (buffer-string)))))
     (unless (string= "" output)
       (message "%s" output))
     (revert-buffer)
     (unless (eql status 0)
       (display-buffer buffer)
       (error "Failed to %s (exit code %s): see the messages in %s"
              action status (buffer-name buffer)))
     status))

 (defun my-init--clipboard-image-to-file (file)
   "Save the image in clipboard as FILE, and wait until it is done.
Uses ImageMagick on Windows, and xclip on Linux.
(v1, available in occisn/emacs-utils GitHub repository + adaptations)"
   (let ((file (expand-file-name file)) ; the shell does not expand a quoted ~
         (tool (if *my-init--windows-p* "ImageMagick" "xclip")))
     (when (and *my-init--windows-p*
                (not (my-init--file-exists-p *imagemagick-convert-program*)))
       (error "Unable to paste image from clipboard to file, since *imagemagick-convert-program* does not contain valid content: %s" *imagemagick-convert-program*))
     (message "Pasting image from clipboard to %s with %s." file tool)
     (call-process-shell-command
      (if *my-init--windows-p*
          (concat "\"" *imagemagick-convert-program* "\" clipboard: \"" file "\"")
        (concat "xclip -selection clipboard -t image/png -o > " (shell-quote-argument file))))
     ;; the shell creates an empty file when xclip fails:
     (when (equal 0 (file-attribute-size (file-attributes file)))
       (delete-file file))
     (unless (file-exists-p file)
       (error "No image could be pasted from clipboard with %s" tool))))) ; end of init section


;;; ===
;;; ==================================
;;; ===== UTILS: DATES AND TIMES =====
;;; ==================================

(my-init--with-duration-measured-section 
 t
 "Utilities for dates and times"
 
 (cl-defun my/today-in-French (&optional with-day-in-week-p)
   "Return '25 août 2023' or similar.
If WITH-DAY-IN-WEEK-P, return 'mardi 25 août 2023' or similar
(v2, available in occisn/elisp-utils GitHub repository)"
   (let* ((today-DD (format-time-string "%d"))   ; 01, 02
          (day-number-in-French
           (cond
            ((string= today-DD  "01") "1er")
            ((string= today-DD  "02") "2")
            ((string= today-DD  "03") "3")
            ((string= today-DD  "04") "4")
            ((string= today-DD  "05") "5")
            ((string= today-DD  "06") "6")
            ((string= today-DD  "07") "7")
            ((string= today-DD  "08") "8")
            ((string= today-DD  "09") "9")
            (t today-DD)))
          (today-MM (format-time-string "%m"))   ; 01, 02
          (month-in-French
           (cond
            ((string= today-MM  "01") "janvier")
            ((string= today-MM  "02") "février")
            ((string= today-MM  "03") "mars")
            ((string= today-MM  "04") "avril")
            ((string= today-MM  "05") "mai")
            ((string= today-MM  "06") "juin")
            ((string= today-MM  "07") "juillet")
            ((string= today-MM  "08") "août")
            ((string= today-MM  "09") "septembre")
            ((string= today-MM  "10") "octobre")
            ((string= today-MM  "11") "novembre")
            ((string= today-MM  "12") "décembre")
            (t (error "Month not recognized: %s" today-MM)))
           )
          (today-YYYY (format-time-string "%Y")) ; 2023
          (today-in-French
           (concat day-number-in-French
                   " "
                   month-in-French
                   " "
                   today-YYYY))) ; end of let*
     
     (if with-day-in-week-p
         (let* ((day-in-week (format-time-string "%u")) ; 1, 2... 7
                (day-in-week-in-French
                 (cond
                  ((string= day-in-week "1") "lundi")
                  ((string= day-in-week "2") "mardi")
                  ((string= day-in-week "3") "mercredi")
                  ((string= day-in-week "4") "jeudi")
                  ((string= day-in-week "5") "vendredi")
                  ((string= day-in-week "6") "samedi")
                  ((string= day-in-week "7") "dimanche")
                  (t (error "Day in week not recognized: %s" day-in-week)))))
           (concat day-in-week-in-French " " today-in-French))
       today-in-French))) ; end of defun

 ) ; end of init section


;;; ====
;;; =========================
;;; ===== FUNCTION KEYS =====
;;; =========================

(my-init--with-duration-measured-section 
 t
 "Function keys"

 ;; F1 = init.el
 
 (if (my-init--file-exists-p *this-init-file*)
     (global-set-key '[(f1)] (lambda () (interactive)
                               (find-file *this-init-file*)))
   (my-init--warning "Cannot assign f1 to *this-init-file* since its content is not valid: %s" *this-init-file*))
 
 ;; F2 = claude in claude-sandbox, C-u F2 = in Downloads (see 'quick-claude' in init--shells.el)

 ;; F3, F4 = Emacs macros

 ;; F5 = activate 'Commun' directory with projectile (see 'my/activate-Commun-projectile')

 (global-set-key '[(f5)] #'my/activate-Commun-projectile)

 ;; F6, F7 = calc (see below)

 (global-set-key '[(f6)] #'my/calc-read-macro)

 (global-set-key '[(f7)] #'my/calc-select-markdown-code-and-read-calc-macro)

 ;; F8

 (global-set-key '[(f8)] (lambda () (interactive)
                           (insert (format-time-string "%Y-%m-%d"))))
 ;; 2025-10-15 or similar
 ;; see 'my/today-YYYY-MM-DD' in occisn/elisp-utils GitHub repository
 
 (global-set-key '[(M-f8)] (lambda () (interactive)
                             (insert (my/today-in-French t)))) 
 
 (global-set-key '[(C-f8)] (lambda () (interactive)
                             (if (not (eq major-mode 'org-mode))
                                 (message "Cannot implement C-F8 since not in org-mode.")
                               (progn
                                 (insert "#+TITLE: ")
                                 (newline)
                                 (insert "#+DATE: ")
                                 (newline)
                                 (newline)
                                 (insert "Participants : ")
                                 (newline)
                                 (newline)
                                 (forward-line -6)
                                 (org-end-of-line)))))
 
 ;; F9

 (if (my-init--file-exists-p *my-main-directory*)
     (global-set-key '[(f9)] (lambda () (interactive)
                               ;; open dired at the root of main project
                               (require 'projectile)
                               (require 'counsel-projectile)
                               (let ((projectile-switch-project-action
                                      (lambda ()
                                        (projectile-dired))))
                                 (counsel-projectile-switch-project-by-name *my-main-directory*))) )
   (my-init--warning "Cannot assign f9 to *my-main-directory* since its content is not valid: %s" *my-main-directory*))
 
 

 ;; F10

 (if (my-init--file-exists-p *F10-file*)
     (global-set-key '[(f10)] (lambda () (interactive)
                                (find-file *F10-file*)))
   (my-init--warning "Cannot assign f10 to *F10-file* since its content is not valid: %s" *F10-file*))

 ;; S-F10: personal todo file, whatever the context (perso or pro)
 ;; (same as [1] in the org-mode hydra)
 ;; (same as `C-c d 1` from org-mode on professional laptop) 

 (if (my-init--file-exists-p *F10-file-perso*)
     (global-set-key '[(shift f10)] (lambda () (interactive)
                                      (find-file *F10-file-perso*)))
   (my-init--warning "Cannot assign S-f10 to *F10-file-perso* since its content is not valid: %s" *F10-file-perso*))


 ;; F11 = full screen

 ;; F12

 (if (my-init--file-exists-p *F12-temp-file*)
     (global-set-key '[(f12)] (lambda () (interactive)
                                (find-file *F12-temp-file*)))
   (my-init--warning "Cannot assign f12 to *F12-temp-file* since its content is not valid: %s" *F12-temp-file*))) ; end of init section


;;; ====
;;; =====================
;;; ===== CLIPBOARD =====
;;; =====================


(my-init--with-duration-measured-section 
 t
 "Clipboard"

 (unless (my-init--file-exists-p *imagemagick-convert-program*)
   (my-init--warning "*imagemagick-convert-program* does not contain valid content: %s" *imagemagick-convert-program*))

 ) ; end of init section


;;; ===
;;; ====================
;;; ===== EXIT LOG =====
;;; ====================

;; Diagnostic for a rare freeze when quitting Emacs on Windows (the last
;; message shown is "Wrote .../places", from `save-place-kill-emacs-hook').
;; Each function of `kill-emacs-hook' is logged when it starts and ends, then
;; a final line once all hooks are done. After a freeze, the last line of
;; `*exit-log-file*' tells where it stopped:
;;   - "start X" without "end X"  : hook X hangs
;;   - "all hooks done"           : the hang is in the C shutdown (child
;;                                  processes, clipboard handover, ...)
;;
;; Findings (2026-11-18): 33 exits logged since 2026-10-16, ALL reached
;; "all hooks done" (whole hook run ~0.4 s; only process = server listen,
;; 0 server clients). So the freeze is NOT in a hook but in the C shutdown;
;; "Wrote .../places" merely stays on screen because nothing after it prints.
;; Note: a clean exit and a frozen one leave the same log, so note the time of
;; each freeze to match it to an entry.
;;
;; Leading hypothesis (unconfirmed): clipboard handover. Emacs on Windows only
;; promises the clipboard text (delayed rendering); at exit it must open the
;; clipboard to hand the real text to Windows. If another program holds the
;; clipboard open at that moment (Win+V clipboard history / cloud sync,
;; Office, remote desktop, clipboard manager), Emacs can wait forever.
;; To confirm:
;;   - during a freeze, before killing Emacs: press Win+V or copy something in
;;     another app; if Emacs then exits by itself, the clipboard is the cause;
;;   - as a workaround test: copy a short text in Notepad just before quitting
;;     (Emacs then no longer owns the clipboard); if freezes stop, confirmed.
;; Do not probe the clipboard from this log: there is no Lisp test for CLIPBOARD
;; ownership (`w32--selection-owner-p' ignores it), and reading the clipboard
;; at exit could hang at the same place.
;; If confirmed, fix: a last `kill-emacs-hook' function that hands the clipboard
;; over to Windows before the C shutdown.
;;
;; Update (2026-12-05): during the freeze of 2026-12-04, copy/paste was ALSO
;; blocked in every other Windows application. So Emacs itself was holding the
;; clipboard open, not waiting for another program. Emacs 30 source
;; (src/w32select.c) fits: at exit, `term_w32select' destroys the clipboard
;; owner window, which triggers WM_RENDERALLFORMATS -> `render_all', which does
;; OpenClipboard, runs Lisp code conversion, then CloseClipboard. A hang in
;; between blocks the clipboard system-wide until Emacs is killed.
;; Fix below: `my-init--clipboard-handover-at-exit' (kill-emacs-hook, depth 90)
;; gives Emacs's clipboard text to PowerShell `Set-Clipboard'; Emacs then no
;; longer owns the clipboard and `render_all' is never called. Its outcome is
;; logged as a "clipboard handover: ..." line. If freezes continue with that
;; line reporting success, the hypothesis is wrong.

(my-init--with-duration-measured-section
 t
 "Exit log"

 (defvar *exit-log-file* (expand-file-name "exit-log.txt" user-emacs-directory)
   "File where the steps of Emacs shutdown are logged, to locate rare exit freezes.")

 (defun my-init--exit-log (format-string &rest args)
   "Append a timestamped line made of FORMAT-STRING and ARGS to `*exit-log-file*'.
Writes silently (no \"Wrote ...\" message) and never signals an error."
   (ignore-errors
     (write-region (concat (format-time-string "%Y-%m-%d %H:%M:%S.%3N ")
                           (apply #'format format-string args)
                           "\n")
                   nil *exit-log-file* 'append 'silent)))

 (defun my-init--exit-log-before-kill-emacs (&rest _)
   "Log the state of Emacs, then wrap each `kill-emacs-hook' function in log lines.
Used as :before advice on `kill-emacs', so it runs once quitting is confirmed
and before any hook. Wrapping happens here rather than at init time so that
hooks added later (org-persist, projectile...) are covered too."
   (ignore-errors
     (when (> (or (file-attribute-size (file-attributes *exit-log-file*)) 0) 200000)
       (delete-file *exit-log-file*))
     (my-init--exit-log "=== kill-emacs (pid %d) ===" (emacs-pid))
     (my-init--exit-log "processes: %S"
                        (mapcar (lambda (p) (list (process-name p) (process-status p)))
                                (process-list)))
     (my-init--exit-log "server clients: %d"
                        (if (boundp 'server-clients) (length server-clients) 0))
     (setq kill-emacs-hook
           (mapcar (lambda (fn)
                     (lambda ()
                       (my-init--exit-log "start %S" fn)
                       (unwind-protect (funcall fn)
                         (my-init--exit-log "end   %S" fn))))
                   (remq t (default-value 'kill-emacs-hook))))
     (add-hook 'kill-emacs-hook
               (lambda () (my-init--exit-log "all hooks done; C shutdown follows"))
               100)))

 (advice-add 'kill-emacs :before #'my-init--exit-log-before-kill-emacs)

 ;; Clipboard handover at exit (Windows GUI only): see the 2026-12-05 notes
 ;; above. Emacs gives its clipboard text to PowerShell, so that the C
 ;; shutdown has nothing left to render.

 (defvar *my-init--clipboard-handover-timeout* 5
   "Seconds to wait for PowerShell to take over the clipboard at exit.")

 (defun my-init--emacs-owns-clipboard-p ()
   "Return non-nil if Emacs currently owns the Windows clipboard text.
`w32-get-clipboard-data' returns nil when the text on the clipboard is
Emacs's own (still waiting for delayed rendering), and also when the
clipboard holds no text: the targets tell these two cases apart."
   (and (fboundp 'w32-get-clipboard-data)
        (fboundp 'w32-selection-targets)
        (null (w32-get-clipboard-data))
        (let ((targets (w32-selection-targets 'CLIPBOARD)))
          (and targets
               (seq-some (lambda (target)
                           (memq target '(STRING UTF8_STRING OEM_STRING)))
                         targets)))))

 (defun my-init--clipboard-handover-at-exit ()
   "If Emacs owns the clipboard, hand its text over to Windows through PowerShell.
Run from `kill-emacs-hook', so that Emacs no longer owns the clipboard when
its C shutdown would otherwise render it (`render_all' in w32select.c, which
can hang while holding the clipboard open and so block it for every
application). The text is written to a temporary file read by PowerShell
`Set-Clipboard'. PowerShell runs asynchronously and Emacs waits with
`read-event', so that it keeps dispatching its window messages, which the
clipboard takeover needs (a synchronous `call-process' would deadlock). Gives
up after `*my-init--clipboard-handover-timeout*' seconds. Never signals."
   (condition-case err
       (if (not (my-init--emacs-owns-clipboard-p))
           (my-init--exit-log "clipboard handover: Emacs does not own the clipboard")
         (let ((text (or gui--last-selected-text-clipboard
                         (car kill-ring))))
           (if (or (not (stringp text)) (string-empty-p text))
               (my-init--exit-log "clipboard handover: no text to hand over")
             (let* ((temp-file (make-temp-file "emacs-clipboard-" nil ".txt"))
                    (windows-file (replace-regexp-in-string "/" "\\\\" temp-file))
                    (ps-command (format "Set-Clipboard -Value ([IO.File]::ReadAllText('%s', [Text.Encoding]::UTF8))"
                                        (replace-regexp-in-string "'" "''" windows-file t t)))
                    (start (float-time))
                    process)
               (let ((coding-system-for-write 'utf-8-dos))
                 (write-region (string-replace "\0" "\\0" (substring-no-properties text))
                               nil temp-file nil 'silent))
               (setq process (make-process
                              :name "clipboard-handover"
                              :command (list "powershell.exe" "-NoProfile" "-NonInteractive"
                                             "-Command" ps-command)
                              :connection-type 'pipe
                              :noquery t))
               ;; Wait with `read-event', not `accept-process-output': Emacs
               ;; dispatches window messages (here WM_DESTROYCLIPBOARD, which
               ;; Set-Clipboard waits for) only while it also waits for
               ;; keyboard input (`sys_select' in w32proc.c). A keystroke read
               ;; here is lost, which does not matter at exit.
               (while (and (process-live-p process)
                           (< (- (float-time) start) *my-init--clipboard-handover-timeout*))
                 (read-event nil nil 0.1))
               (if (process-live-p process)
                   (progn (delete-process process)
                          (my-init--exit-log "clipboard handover: TIMEOUT after %.1f s, PowerShell killed"
                                             (- (float-time) start)))
                 (my-init--exit-log "clipboard handover: PowerShell exit %S in %.1f s; Emacs owns clipboard: %S"
                                    (process-exit-status process)
                                    (- (float-time) start)
                                    (and (my-init--emacs-owns-clipboard-p) t)))
               (ignore-errors (delete-file temp-file))))))
     (error (my-init--exit-log "clipboard handover: error %S" err))))

 (when (and *my-init--windows-p* (fboundp 'w32-get-clipboard-data))
   ;; depth 90: after the other hooks, before the "all hooks done" log line
   (add-hook 'kill-emacs-hook #'my-init--clipboard-handover-at-exit 90))

 ) ; end of init section


;;; ===
;;; ==================================
;;; ===== HELP AND DOCUMENTATION =====
;;; ==================================

(my-init--with-duration-measured-section 
 t
 "Help and documentation"

 (use-package helpful
   :commands (helpful-callable helpful-variable helpful-command helpful-key)
   :custom
   (counsel-describe-function-function #'helpful-callable)
   (counsel-describe-variable-function #'helpful-variable)
   :config (my-init--message-package-loaded "helpful")
   :bind
   ([remap describe-function] . counsel-describe-function)
   ([remap describe-command] . helpful-command)
   ([remap describe-variable] . counsel-describe-variable)
   ([remap describe-key] . helpful-key))

 (defhydra hydra-help (:exit t :hint nil) ;  :columns 1)
   "
^Help and documentation:
^-----------------------

C-h v describe variable
C-h P describe package
C-h k describe key
C-h i info
C-h l previous keystrokes
C-h m describe major and minor modes
C-h f describe function
C-c C-h list of avaible commands, mode by mode
C-h C-a splash screen
C-h r Emacs manual
M-x emacs-index-search
C-u C-x = shows face under point, among other information

l to go back in Emacs documentation

M-x list-[c]olors-display

(end)
"
   ("c" #'list-colors-display))) ; end of init section

;;; ===
;;; ===================
;;; ===== GENERAL =====
;;; ===================

(my-init--with-duration-measured-section 
 t
 "General"

 ;; in order <enter> key of righ-hand-side numerical keypad to behave as main <return> key:
 (define-key key-translation-map (kbd "<enter>") (kbd "<return>"))
 (define-key key-translation-map (kbd "C-<enter>") (kbd "C-<return>"))
 (define-key key-translation-map (kbd "M-<enter>") (kbd "M-<return>"))

 ;; Disable autosave :
 (setq auto-save-default nil)

 ;; avoid custom:
 (setq custom-file (concat user-emacs-directory "/custom.el"))
 ;; "If you don't load the file with (load-file custom-file) somewhere in your init.el,
 ;; none of the settings defined via customize will be applied."

 ;; how unfinished commands in the echo area:
 (setq echo-keystrokes 0.1) ; or -1
 ;; documentation: M-x describe-variable (C-h v) echo-keystrokes
 ;;
 ;; " When you start typing a multi-key command (like C-x which begins many commands),
 ;; Emacs will show what you've typed so far in the echo area
 ;; The value determines the delay (in seconds) before showing these incomplete keystrokes"
 ;;
 ;; inspiration: https://www.emacswiki.org/emacs/EmacsNiftyTricks
 ;;
 ;; possible alernative: use-package command-log-mode
 ;;    then (command-log-mode)

 ;; backup files:
 (setq backup-directory-alist `((".*" . ,temporary-file-directory)))
 (setq auto-save-file-name-transforms `((".*" ,temporary-file-directory t)))

 ;; lock files (.#foo): keep them out of the (Dropbox-synced) source trees.
 ;; A lock written by the Emacs of one environment is unreadable from the
 ;; other (a WSL symlink is an NTFS reparse point Windows cannot follow), which
 ;; breaks tree walkers and syncs junk. Note the trade-off: locks now live in a
 ;; per-environment temporary directory, so Emacsen of different environments
 ;; no longer see each other's locks at all.
 (if (>= emacs-major-version 28)
     (setq lock-file-name-transforms `((".*" ,temporary-file-directory t)))
   (my-init--warning "Could not set lock-file-name-transforms since emacs version is not >= 28"))

 (if (>= emacs-major-version 28)
     (use-package keycast
       :commands (keycast-mode-line-mode)
       :config (my-init--message-package-loaded "keycast"))
   (my-init--warning "Could not use package keycast since emacs version is not >= 28"))

 ;; to launch:
 ;;    (keycast-mode-line-mode 1)
 ;;    M-x keycast-mode-line-mode

 ) ; end of init section


;;; ===
;;; ====================
;;; ===== ENCODING =====
;;; ====================

(my-init--with-duration-measured-section 
 t
 "Encoding"

 ;; You can force Emacs to read a file in a specific encoding with ‘C-x RET c C-x C-f’.
 
 ;; If you opened a file and EMACS determined the encoding incorrectly, you can use ‘M-x revert-buffer-with-coding-system’, to reload the file with a named encoding.
 
 ;; reference: https://www.masteringemacs.org/article/working-coding-systems-unicode-emacs

 ;; Notepad file shall be saved under UTF8 format in order to be properly read in Emacs

 ;; https://superuser.com/questions/549497/how-to-switch-back-text-encoding-to-utf-8-with-emacs
 ;; C-h C <ret> and you'll see a buffer explaining the characteristics of your buffer.
 ;; M-x revert-buffer-with-coding-system. One of latin-1 or utf-8 should work, depending on the file.
 ;; You can also mark the entire file with C-x h and then try M-x recode-region.
 ;; It will ask you for Text was really in and But was interpreted as.
 ;; For the first file in your question, it looks like it should be latin-1 and utf-8,
 ;; and for the second example it should probably be the other way around, utf-8 and latin-1.

 (prefer-coding-system 'utf-8)
 (my-init--message2 "Encoding: (prefer-coding-system 'utf-8)")
 ;; "Add CODING-SYSTEM at the front of the priority list for automatic detection.
 ;; This also sets the following coding systems:
 ;;   o coding system of a newly created buffer
 ;;   o default coding system for subprocess I/O
 ;; This also sets the following values:
 ;;   o default value used as ‘file-name-coding-system’ for converting file names
 ;;   o default value for the command ‘set-terminal-coding-system’
 ;; o default value for the command ‘set-keyboard-coding-system’"

 (set-default-coding-systems 'utf-8)
 (my-init--message2 "Encoding: (set-default-coding-systems 'utf-8)")
 ;; Set default value of various coding systems to CODING-SYSTEM.
 ;; This sets the following coding systems:
 ;;  o coding system of a newly created buffer
 ;;  o default coding system for subprocess I/O
 ;;This also sets the following values:
 ;;  o default value used as ‘file-name-coding-system’ for converting file names
 ;;      if CODING-SYSTEM is ASCII-compatible
 ;;  o default value for the command ‘set-terminal-coding-system’
 ;;  o default value for the command ‘set-keyboard-coding-system’
 ;;      if CODING-SYSTEM is ASCII-compatible

 ;; (set-selection-coding-system 'utf-8) 

 (set-terminal-coding-system 'utf-8)
 (my-init--message2 "Encoding: (set-terminal-coding-system 'utf-8)")
 
 ;; Set coding system of terminal output to CODING-SYSTEM.
 ;; All text output to TERMINAL will be encoded with the specified coding system.

 (let ((tmp (if (boundp 'keyboard-coding-system) keyboard-coding-system "UNBOUND")))
   (set-keyboard-coding-system 'utf-8)
   (my-init--message2 "Encoding: keyboard-coding-system was %s and is now %s" tmp keyboard-coding-system))
 ;; Set coding system for keyboard input

 ;; new 2019-12-27 :
 (set-language-environment 'utf-8)
 (my-init--message2 "Encoding: (set-language-environment 'utf-8)")
 ;; Set up multilingual environment

 (let ((tmp (if (boundp 'locale-coding-system) locale-coding-system "UNBOUND")))
   (setq locale-coding-system 'utf-8)
   (my-init--message2 "Encoding: locale-coding-system was %s and is now %s" tmp locale-coding-system))
 
 ;; Coding system to use with system messages.
 ;; Also used for decoding keyboard input on X Window system, and for encoding standard output and error streams.

 ;; backwards compatibility as default-buffer-file-coding-system is deprecated in 23.2.
 (let ((tmp (if (boundp 'buffer-file-coding-system) buffer-file-coding-system "UNBOUND")))
   (setq buffer-file-coding-system 'utf-8)
   (my-init--message2 "Encoding: buffer-file-coding-system was %s and is now %s" tmp buffer-file-coding-system))
 ;; buffer-file-coding-system = Coding system to be used for encoding the buffer contents on saving.

 ;; Treat clipboard input as UTF-8 string first; compound text next, etc.
 (let ((tmp (if (boundp 'x-select-request-type) x-select-request-type "UNBOUND")))
   (setq x-select-request-type '(UTF8_STRING COMPOUND_TEXT TEXT STRING))
   (my-init--message2 "Encoding: x-select-request-type was %s and is now %s" tmp x-select-request-type))
 ;; Data type request for X selection.

 ;; redundant with above?
 (set-language-environment "UTF-8")
 (my-init--message2 "Encoding: (set-language-environment \"UTF-8\")")
 ;; Most recently used system locale for messages.

 (let ((tmp (if (boundp 'slime-net-coding-system) slime-net-coding-system "UNBOUND")))
   (setq slime-net-coding-system 'utf-8-unix)
   (my-init--message2 "Encoding: slime-net-coding-system was %s and is now %s" tmp slime-net-coding-system))
 ;; Coding system used for network connections.

 ;; `coding-system-for-read' must stay nil: it would also apply to files, and
 ;; convert their line endings when saving.  Only the output of programs needs
 ;; a fixed encoding on Windows, crucial for FIND, GREP and projectile.

 (defun my-init--raw-bytes-to-latin-1 (len)
   "Convert raw bytes to Latin-1 characters in the LEN characters after point.
These bytes are not valid UTF-8: for instance, \\351 becomes é.
Bytes below #xA0 are left as they are, since they are not Latin-1 letters.
Return LEN, as required by `:post-read-conversion'."
   (save-excursion
     (let ((end (+ (point) len))
           (raw-bytes (string ?\[ (unibyte-char-to-multibyte #xA0) ?-
                              (unibyte-char-to-multibyte #xFF) ?\])))
       (while (re-search-forward raw-bytes end t)
         (let ((char (multibyte-char-to-unibyte (char-before))))
           (delete-char -1)
           (insert char)))))
   len)

 (when *my-init--windows-p*
   (define-coding-system 'my-init--utf-8-or-latin-1
     "UTF-8 with Windows line endings; bytes which are not UTF-8 are read as Latin-1."
     :coding-type 'utf-8
     :mnemonic ?U
     :charset-list '(unicode)
     :eol-type 'dos
     :post-read-conversion #'my-init--raw-bytes-to-latin-1)
   ;; Programs started through the Windows command shell: rg, grep, dir...
   ;; Not for all programs: Magit sends back to git the text it has read, so
   ;; this text must not be converted.
   (add-to-list 'process-coding-system-alist
                '("[cC][mM][dD][pP][rR][oO][xX][yY]" . (my-init--utf-8-or-latin-1 . undecided-dos))))

 ;; to solve the problem encountered with doc-view related to accent in file name: 
 (let ((tmp (if (boundp 'default-process-coding-system) default-process-coding-system "UNBOUND")))
   (setq default-process-coding-system (if *my-init--windows-p* '(utf-8-dos . latin-1) '(utf-8 . utf-8)))
   (my-init--message2 "Encoding: default-process-coding-system was %s and is now %s" tmp default-process-coding-system))
 ;; (setq default-process-coding-system '(utf-8 . latin-1)) ; cp1252-dos cp850-dos
 ;; (setq file-name-coding-system 'latin-1)
 ;; (setq default-process-coding-system '(utf-8-dos . cp1251-dos))
 ;; (setq default-process-coding-system '(utf-8 . cp1251-dos))
 ;; the above allows 'my-init--open-with-external-program' (Sumatra, Irfan, ...), unzip, pdf to work properly
 ;;     without 'encode-filename-or-directory-for-cmd' just below

 (when *my-init--windows-p*
   (defun my-init--encode-filename-or-directory-for-cmd (file-name)
     "Return FILE-NAME (which can also be a directory or a path) in an encoding which allows injecting in cmd"
     (encode-coding-string file-name 'latin-1))

   (defun my-w32explore-fix-encoding (orig-fun &rest args)
     "Solve the issue with Ctrl-RET in dired, which was not able to open directory when accents in path.
This advice changes the encoding of the argument given to w32explore function in w32-browser.el, which calls shell-execute"
     (let* ((file-name (car args))
            (file-name-with-fixed-encoding (my-init--encode-filename-or-directory-for-cmd file-name)))
       (apply orig-fun file-name-with-fixed-encoding (cdr args))))
   (advice-add 'w32explore :around #'my-w32explore-fix-encoding))

 ;; PREVIOUS VERSION:
 ;; ... which was triggering:
 ;;      Warning: ‘defadvice’ is an obsolete macro (as of 30.1); use ‘advice-add’ or ‘define-advice’
 ;;  (defadvice w32explore (before w32explore-fix-encoding (arg))
 ;;    "Solve the issue with Ctrl-RET in dired, which was not enable to open directory when accents in path.
 ;; This advice changes the encoding of the argument given to w32explore function in w32-browser.el, which calls shell-execute"
 ;;    (let* ((file-name (ad-get-arg 0))
 ;;       (file-name-with-fixed-encoding (my-init--encode-filename-or-directory-for-cmd file-name)))
 ;;      (ad-set-arg 0 file-name-with-fixed-encoding)))
 ;;  (ad-activate 'w32explore)
 ) ; end of init section


;;; ===
;;; ========================================
;;; ==== UNICODE AND FRENCH CHARACTERS =====
;;; ========================================

;;; αβγδεζηθικλμνξοπρστυφχψω
;;; ΑΒΓΔΕΖΗΘΙΚΛΜΝΞΟΠΡΣΤΥΦΧΨΩ

;;; Unicode : http://xahlee.info/comp/unicode_index.html

(my-init--with-duration-measured-section 
 t
 "Unicode and French characters"

 ;; Keybinding for french capital letters with accent or similar:

 (global-set-key (kbd "C-é") (lambda () (interactive) (insert "É")))
 (global-set-key (kbd "C-è") (lambda () (interactive) (insert "È")))
 (global-set-key (kbd "C-à") (lambda () (interactive) (insert "À")))
 (global-set-key (kbd "C-ç") (lambda () (interactive) (insert "Ç")))
 (global-set-key (kbd "C-ù") (lambda () (interactive) (insert "œ")))

 ;; C-x = --> it displays information about the character currently under the cursor.

 ;; To search and insert Unicode : C-x 8 RET or M-x counsel-unicode-char

 ;; http://ergoemacs.org/emacs/emacs_n_unicode.html
 ;; https://stackoverflow.com/questions/2030810/accented-characters-on-emacs
 ) ; end of init section



;;; end of init--core.el
