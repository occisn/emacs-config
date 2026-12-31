;;; -*- lexical-binding: t; byte-compile-warnings: (not docstrings docstrings-wide) -*-

;;; ===
;;; ==================
;;; ===== SHELLS =====
;;; ==================

(my-init--with-duration-measured-section
 t
 "shells"

 ;; === Display line number in shell scripts (incl. Windows .bat/.cmd/.ps1)

 (dolist (mode '(sh-mode-hook bash-ts-mode-hook bat-mode-hook powershell-mode-hook))
   (add-hook mode (lambda () (display-line-numbers-mode 1))))

 ;; === eshell

 (defun my--org-babel-load-eshell (&rest _args)
   (message "Preparing org-mode babel for eshell...")
   (add-to-list 'org-babel-load-languages '(eshell . t))
   (org-babel-do-load-languages 'org-babel-load-languages org-babel-load-languages)
   (advice-remove 'org-babel-execute-src-block #'my--org-babel-load-eshell))

 (advice-add 'org-babel-execute-src-block
             :before #'my--org-babel-load-eshell)

 (with-eval-after-load 'org
   (add-to-list 'org-babel-load-languages '(eshell . t))
   (org-babel-do-load-languages 'org-babel-load-languages org-babel-load-languages))

 (defun my--eshell-open-if-necessary ()
   "Check that eshell is open. Otherwise, open it."
   (let ((eshell-buffer (get-buffer "*eshell*")))
     (unless (and eshell-buffer (buffer-live-p eshell-buffer))
       (message "eshell is not opened... opening eshell...")
       (eshell))))

 (declare-function eshell-send-input "eshell") ; to avoid compilation warning
 (with-eval-after-load 'eshell
   (defun my--eshell-send-cmd (cmd)
     "Send CMD to eshell REPL (and open eshell before if necessary)."
     (interactive)
     (my--eshell-open-if-necessary)
     (with-current-buffer "*eshell*"
       (message "Sending command to eshell: %s" cmd)
       (goto-char (point-max))
       (insert cmd)
       (eshell-send-input))))

 (declare-function my--eshell-send-cmd "eshell") ; to avoid compilation warning
 (with-eval-after-load 'eshell
   (defun my--eshell-cd-to-directory-of-current-buffer-if-not-the-case ()
     "Send cd command to eshell REPL so that to change eshell current directory to the directory of the current buffer, only if already not the case"
     (interactive)
     (my--eshell-open-if-necessary)
     (if (string=
          default-directory
          (with-current-buffer "*eshell*" default-directory))
         (message "eshell current directory is already the right one")
       (my--eshell-send-cmd (concat "cd " default-directory)))))

 (defvar eshell-prompt-regexp)
 ;; to avoid Warning: reference to free variable ‘eshell-prompt-regexp’
 (with-eval-after-load 'eshell
   (defun my--eshell-wait-command-termination ()
     "Wait current command is eshell is terminated."
     (let ((eshell-buffer (get-buffer "*eshell*")))
       (with-current-buffer eshell-buffer
         (let ((prompt-regexp eshell-prompt-regexp))
           (while (progn
                    (goto-char (point-max))
                    (forward-line 0)
                    (not (looking-at-p prompt-regexp)))
             (accept-process-output (get-buffer-process eshell-buffer) 0.1)))))))

 ;; === cmd syntax highlighting in org-mode source blocks
 (with-eval-after-load 'org-src
   (add-to-list 'org-src-lang-modes '("cmd" . bat)))

 ;; === cmd shell (Windows only)

 (when *my-init--windows-p*
   (defun my/open-cmd-shell-external ()
     "Open cmd in a native window, within the directory of current buffer (if it is a dired or a file)."
     (interactive)
     (if (or (buffer-file-name) (derived-mode-p 'dired-mode))
         (let ((proc (start-process "cmd" nil "cmd.exe" "/C" "start" "cmd.exe" "/K" "cd" default-directory)))
           (set-process-query-on-exit-flag proc nil)
           (message "Native cms window opened in %s" default-directory))
       (let ((proc (start-process "powershell" nil "cmd.exe" "/C" "start" "cmd.exe")))
         (set-process-query-on-exit-flag proc nil)
         (message "No directory identified. Native cmd window opened."))))

   (defun my/open-cmd-shell-in-emacs ()
     "Open a Windows cmd.exe shell inside an Emacs buffer, using UTF-8 encoding and starting in the current buffer's directory (if any)."
     (interactive)
     (let* ((default-dir (if (or (buffer-file-name) (derived-mode-p 'dired-mode))
                             (file-name-directory (or (buffer-file-name) default-directory))
                           (expand-file-name "~")))
            (buffer-name (generate-new-buffer-name "*cmd*"))
            (coding-system-for-read 'utf-8)
            (coding-system-for-write 'utf-8))
       (with-current-buffer (get-buffer-create buffer-name)
         (setq default-directory default-dir)
         ;; Start cmd in UTF-8 mode (codepage 65001) and set to correct directory
         (apply #'make-comint-in-buffer "cmd" (current-buffer)
                "cmd.exe" nil
                (list "/K" (format "chcp 65001 > nul && cd /d \"%s\"" default-dir)))
         (pop-to-buffer (current-buffer))
         (message "cmd.exe started in %s (UTF-8 mode)" default-dir)))))

 ;; === powershell

 (use-package powershell
   :commands (powershell-mode)
   :config (my-init--message-package-loaded "powershell"))

 (when *my-init--windows-p*
   (defun my/open-powershell-external ()
     "Open Powershell in a native window, within the directory of current buffer (if it is a dired or a file)."
     (interactive)
     (if (or (buffer-file-name) (derived-mode-p 'dired-mode))
         (let ((proc (start-process "powershell" nil "cmd.exe" "/C" "start" "powershell.exe" "-NoExit" "-Command" (format "Set-Location '%s'" default-directory))))
           (set-process-query-on-exit-flag proc nil)
           (message "Native Powershell window opened in %s" default-directory))
       (let ((proc (start-process "powershell" nil "cmd.exe" "/C" "start" "powershell.exe" "-NoExit")))
         (set-process-query-on-exit-flag proc nil)
         (message "No directory identified. Native Powershell window opened."))))

   (defun my/open-powershell-in-emacs ()
     "Open PowerShell inside an Emacs buffer, using UTF-8 encoding,
and starting in the current buffer's directory (if any)."
     (interactive)
     (let* ((default-dir (if (or (buffer-file-name) (derived-mode-p 'dired-mode))
                             (file-name-directory (or (buffer-file-name) default-directory))
                           (expand-file-name "~")))
            (buffer-name (generate-new-buffer-name "*PowerShell*"))
            (process-environment (cons "CHCP=65001" process-environment))
            (coding-system-for-read 'utf-8)
            (coding-system-for-write 'utf-8))
       (with-current-buffer (get-buffer-create buffer-name)
         (setq default-directory default-dir)
         ;; Use UTF-8 mode and set console codepage to 65001 inside PowerShell
         (apply #'make-comint-in-buffer "PowerShell" (current-buffer)
                "powershell.exe" nil
                '("-NoExit" "-Command" "chcp 65001; [Console]::OutputEncoding = [Text.Encoding]::UTF8"))
         (pop-to-buffer (current-buffer))
         (message "PowerShell started in %s (UTF-8 mode)" default-dir)))))

 ;; === msys2 bash (Windows only)

 (when *my-init--windows-p*
 (defun my/open-msys2-external ()
   "Open MSYS2 in a native window, within the directory of current buffer (if it is a dired or a file)."
   (interactive)
   (let ((msys2-shell-cmd (bound-and-true-p *msys2-shell-cmd*)))
     (unless (file-exists-p msys2-shell-cmd)
       (user-error "Could not find MSYS2 shell script at %s" msys2-shell-cmd))
     (if (or (buffer-file-name) (derived-mode-p 'dired-mode))
         (let ((dir default-directory))
           (start-process "msys2" nil msys2-shell-cmd "-defterm" "-here" "-mingw64")
           (message "Native MSYS2 window opened in %s" dir))
       (start-process "msys2" nil msys2-shell-cmd "-defterm" "-mingw64")
       (message "Native MSYS2 window opened."))))

 (defun my/open-msys2-in-emacs ()
   "Open MSYS2 shell inside an Emacs buffer, using UTF-8 encoding
and starting in the current buffer's directory (if any)."
   (interactive)
   (let* ((default-dir (if (or (buffer-file-name) (derived-mode-p 'dired-mode))
                           (file-name-directory (or (buffer-file-name) default-directory))
                         (expand-file-name "~")))
          ;; Path to msys2_shell.cmd
          (msys2-shell-cmd *msys2-shell-cmd*)
          (buffer-name (generate-new-buffer-name "*MSYS2*"))
          (coding-system-for-read 'utf-8)
          (coding-system-for-write 'utf-8))
     (unless (file-exists-p msys2-shell-cmd)
       (user-error "Could not find MSYS2 shell script at %s" msys2-shell-cmd))
     (let ((process-environment (cons "MSYSTEM=MSYS"
                                      (cons "CHERE_INVOKING=1"
                                            process-environment)))
           (process-connection-type t))
       (with-current-buffer (get-buffer-create buffer-name)
         (setq default-directory default-dir)
         (comint-mode)
         ;; Set a custom prompt regexp for better prompt detection
         (setq-local comint-prompt-regexp "^.*\\$ ")
         ;; Launch via cmd.exe which can handle .cmd files
         (let ((proc (make-process
                      :name "MSYS2"
                      :buffer (current-buffer)
                      :command (list "cmd.exe" "/c" msys2-shell-cmd "-defterm" "-no-start" "-here")
                      :connection-type 'pty
                      :coding 'utf-8
                      :filter #'comint-output-filter)))
           (unless (process-live-p proc)
             (user-error "Failed to start MSYS2 process"))
           ;; Insert fake prompt immediately after process is created
           (goto-char (point-max))
           (insert (format "%s@%s MSYS %s\n$ " 
                           (user-login-name)
                           (system-name)
                           default-dir))
           (set-marker (process-mark proc) (point))
           ;; Give it time to initialize
           (sit-for 0.2)
           ;; Send cd command
           (comint-send-string proc (format "cd '%s'\n" default-dir)))
         (pop-to-buffer (current-buffer))
         (message "MSYS2 shell started in %s (UTF-8 mode)" default-dir))))) ) ; end of when *my-init--windows-p* for msys2

 ;; === git bash (Windows only)

 (when *my-init--windows-p*
 (defun my/open-git-bash-external ()
   "Open Git Bash in a native window, within the directory of current buffer (if it is a dired or a file)."
   (interactive)
   (if (or (buffer-file-name) (derived-mode-p 'dired-mode))
       (let ((proc (start-process "git-bash" nil "cmd.exe" "/C" 
                                  "cd" "/d" default-directory "&&"
                                  "start" "" *git-bash-executable* "--login" "-i")))
         (set-process-query-on-exit-flag proc nil)
         (message "Native Git Bash window opened in %s" default-directory))
     (let ((proc (start-process "git-bash" nil "cmd.exe" "/C" "start" "" 
                                *git-bash-executable* "--login" "-i")))
       (set-process-query-on-exit-flag proc nil)
       (message "No directory identified. Native Git Bash window opened."))))

 (defun my/open-git-bash-in-emacs ()
   "Open Git Bash inside an Emacs buffer, using UTF-8 encoding
and starting in the current buffer's directory (if any)."
   (interactive)
   (let* ((default-dir (if (or (buffer-file-name) (derived-mode-p 'dired-mode))
                           (file-name-directory (or (buffer-file-name) default-directory))
                         (expand-file-name "~")))
          ;; Adjust the path if Git is installed elsewhere:
          (bash-path *git-bash-executable*)
          (buffer-name (generate-new-buffer-name "*Git Bash*"))
          (coding-system-for-read 'utf-8)
          (coding-system-for-write 'utf-8))
     (unless (file-exists-p bash-path)
       (user-error "Could not find Git Bash executable (bash.exe)"))
     (let ((process-environment (cons "MSYS_NO_PATHCONV=1" process-environment)))
       (with-current-buffer (get-buffer-create buffer-name)
         (setq default-directory default-dir)
         ;; Use --login to load ~/.bashrc and -i for interactivity
         (apply #'make-comint-in-buffer "Git Bash" (current-buffer)
                bash-path nil '("--login" "-i"))
         ;; Send cd command to ensure directory is correct
         (comint-send-string (get-buffer-process (current-buffer))
                             (format "cd '%s'\n" default-dir))
         (pop-to-buffer (current-buffer))
         (message "Git Bash started in %s (UTF-8 mode)" default-dir))))) ) ; end of when *my-init--windows-p* for git bash

 ;; === eat (pure-elisp terminal emulator — renders TUIs like claude, htop, vim)

 (use-package eat
   :commands (eat eat-mode eat-exec)
   :config (my-init--message-package-loaded "eat"))

 ;; On native Windows Emacs, `eat-exec' fails with "Invalid argument":
 ;; eat prepends `/usr/bin/env sh -c "stty ..."' to every spawned command
 ;; (to set pty dimensions before exec'ing the target), and neither
 ;; `/usr/bin/env' nor `sh' exists on Windows, so `CreateProcess' fails.
 ;; This around-advice temporarily rebinds `make-process' inside
 ;; `eat-exec' so that when eat passes its wrapper-prefixed command
 ;; list, we strip the wrapper and spawn the target command directly.
 ;; Pty sizing is then handled by eat's `eat--adjust-process-window-size'
 ;; hook rather than by the bypassed `stty' call.
 ;;
 ;; FRAGILE: tied to the exact shape of the :command plist built inside
 ;; eat-exec (see eat.el, `defun eat-exec').  If upstream eat changes
 ;; the wrapper prefix, this advice silently becomes a no-op and the
 ;; "Invalid argument" error will return — re-check against
 ;; <https://codeberg.org/akib/emacs-eat/src/branch/master/eat.el>.
 (when *my-init--windows-p*
   (with-eval-after-load 'eat
     (defun my--eat-exec-strip-sh-wrapper (orig-fn &rest args)
       "Around-advice for `eat-exec' on native Windows Emacs.
Rebind `make-process' within ORIG-FN's dynamic extent so that eat's
`/usr/bin/env sh -c ...' command-list prefix (with its `..' sentinel)
is stripped — spawning the target command directly and letting
`CreateProcess' succeed."
       (cl-letf* ((real-make-process (symbol-function 'make-process))
                  ((symbol-function 'make-process)
                   (lambda (&rest mp-args)
                     (let ((cmd (plist-get mp-args :command)))
                       (when (and (listp cmd)
                                  (>= (length cmd) 5)
                                  (equal (nth 0 cmd) "/usr/bin/env")
                                  (equal (nth 1 cmd) "sh")
                                  (equal (nth 2 cmd) "-c")
                                  (equal (nth 4 cmd) ".."))
                         (setq mp-args
                               (plist-put (copy-sequence mp-args)
                                          :command (nthcdr 5 cmd))))
                       (apply real-make-process mp-args)))))
         (apply orig-fn args)))
     (advice-add 'eat-exec :around #'my--eat-exec-strip-sh-wrapper)
     (my-init--message2 "Installed Windows workaround advice on `eat-exec'")))

 ;; === eat mode-switch announcement + per-buffer hydra (all platforms)

 (with-eval-after-load 'eat
   (defun my/eat-emacs-mode-with-hint ()
     "Switch to `eat-emacs-mode' and announce how to return to terminal input."
     (interactive)
     (eat-emacs-mode)
     (message "eat-emacs-mode: standard Emacs keys; select/copy as usual. Press C-c C-j to return to terminal input."))
   (defun my/eat-semi-char-mode-with-hint ()
     "Switch to `eat-semi-char-mode' and announce the new state."
     (interactive)
     (eat-semi-char-mode)
     (message "eat-semi-char-mode: keys forwarded to terminal."))
   (define-key eat-semi-char-mode-map (kbd "C-c C-e")
               #'my/eat-emacs-mode-with-hint)
   ;; `eat-emacs-mode' is a plain function, not `define-minor-mode' —
   ;; there is no `eat-emacs-mode-map'.  Emacs-mode just deactivates
   ;; the semi-char/char overlay maps, leaving `eat-mode-map' active.
   ;; Binding here means the key fires in emacs-mode and is shadowed
   ;; (harmlessly) by the semi-char overlay in the default mode.
   (define-key eat-mode-map (kbd "C-c C-j")
               #'my/eat-semi-char-mode-with-hint)
   (defhydra hydra-eat (:exit t :hint nil)
     "
^eat hydra:
^----------
[e] eat-emacs-mode       (also C-c C-e) -- standard Emacs keys for select/copy
[j] eat-semi-char-mode   (also C-c C-j) -- keys forwarded to terminal (default)
[c] eat-char-mode                       -- full passthrough (rarely needed)
[r] rename this buffer
[k] kill this buffer                    -- ends the shell / Claude session
"
     ("e" #'my/eat-emacs-mode-with-hint)
     ("j" #'my/eat-semi-char-mode-with-hint)
     ("c" #'eat-char-mode)
     ("r" #'rename-buffer)
     ("k" #'kill-current-buffer)))

 ;; === claude in a Windows Terminal tab (shared by Windows and WSL Emacs)

 (defun my-init--claude-default-session-name (dir)
   "Return the default Claude session name proposed for DIR, or nil.
Looks in DIR and its parents for the nearest directory holding a file named
`.claude_session_default_name.<anything>' (e.g. at a repo root), and returns
the first non-blank line of that file, trimmed.  If several such files sit in
the same directory, the first one in alphabetical order wins."
   (let* ((regexp "\\`\\.claude_session_default_name\\..+\\'")
          (root (locate-dominating-file
                 dir
                 (lambda (d)
                   (and (file-directory-p d)
                        (directory-files d nil regexp t))))))
     (when root
       (let ((file (expand-file-name (car (directory-files root nil regexp)) root)))
         (with-temp-buffer
           (insert-file-contents file)
           (goto-char (point-min))
           (when (re-search-forward "^[ \t]*\\([^ \t\n].*?\\)[ \t]*$" nil t)
             (match-string 1)))))))

 (defun my-init--claude-command-with-optional-name (dir)
   "Ask for an optional Claude session name and return the `claude' command line.
The prompt is pre-filled with `my-init--claude-default-session-name' for DIR,
when such a default exists; clear it to get no name.
The session is started with Remote Control enabled, so that it can also be
followed from claude.ai/code or the mobile app.
An empty answer gives \"claude --remote-control\"; otherwise
\"claude --name '<name>' --remote-control '<name>'\", with the name POSIX
single-quoted for bash.  The result is meant to be
embedded in a `bash -c' string passed through wt.exe, which treats `;' as
its own subcommand separator (even inside quotes) and mangles double
quotes, so names containing either are refused."
   (let ((name (string-trim
                (read-string "Claude session name (empty for none): "
                             (my-init--claude-default-session-name dir)))))
     (cond
      ((string-empty-p name) "claude --remote-control")
      ((string-match-p "[;\"]" name)
       (user-error "Session name must not contain `;' or `\"' (Windows Terminal would mangle it)"))
      (t (let ((quoted-name (replace-regexp-in-string "'" "'\\\\''" name)))
           (format "claude --name '%s' --remote-control '%s'"
                   quoted-name quoted-name))))))

 ;; === claude in an Emacs buffer, through ghostel (Windows and WSL/Linux)
 ;;
 ;; ghostel: terminal emulator based on Ghostty's engine (native module).
 ;; Preferred to eat for claude: it supports synchronized output (no
 ;; flicker) and, on Windows, goes through ConPTY, so that WSL gets a real
 ;; terminal which follows the size of the Emacs window.  With eat, Windows
 ;; Emacs only offers pipes: size 0x0 in WSL, and no resizing.

 (use-package ghostel
   :commands (ghostel ghostel-exec)
   :init
   ;; Outside the package directory, so that the module survives package
   ;; upgrades (Windows cannot delete a DLL in use).  When the module is
   ;; missing, ghostel offers to download it.
   (setq ghostel-module-directory (locate-user-emacs-file "ghostel/"))
   :config
   (defun my/ghostel-send-shift-return ()
     "Send Shift-RETURN to the terminal (new line in the claude prompt)."
     (interactive)
     (ghostel-send-key "return" "shift"))
   ;; Leave the function keys to Emacs (F2, F12, M-F8, S-F10...): claude does
   ;; not use them.  `setopt' and not `setq', since the keymap has to be
   ;; rebuilt; and before the `define-key' below, which the rebuild erases.
   (setopt ghostel-keymap-exceptions
           (seq-uniq
            (append ghostel-keymap-exceptions
                    (mapcan (lambda (modifier)
                              (mapcar (lambda (n) (format "%s<f%d>" modifier n))
                                      (number-sequence 1 12)))
                            (list "" "S-" "C-" "M-")))))
   ;; ghostel does not bind the keypad Enter key: Emacs then drops the shift
   ;; and translates it to RET, which submits the claude prompt.
   (dolist (map (list ghostel-semi-char-mode-map ghostel-char-mode-map))
     (define-key map (kbd "S-<kp-enter>") #'my/ghostel-send-shift-return))
   (my-init--message-package-loaded "ghostel"))

 (defhydra hydra-ghostel (:exit t :hint nil)
   "
^Ghostel hydra (claude in Emacs):
^--------------------------------
[e] Emacs keys      (also C-c C-e) -- move, search, select, M-w to copy; output goes on
                                      any printable key returns to the terminal (not with C-u C-c C-e)
[t] frozen copy     (also C-c C-t) -- same, with the output paused
[j] terminal input  (also C-c C-j) -- keys sent to claude (default)
[y] paste           (also C-y)
[c] send C-c        (also C-c C-c)
[w] copy everything (also C-c M-w) -- whole scrollback
[r] rename this buffer
[k] kill this buffer               -- ends the claude session

Always available: C-x..., C-c g, C-c d, M-x, function keys
"
   ("c" #'ghostel-send-C-c)
   ("e" #'ghostel-emacs-mode)
   ("j" #'ghostel-semi-char-mode)
   ("k" #'kill-current-buffer)
   ("r" #'rename-buffer)
   ("t" #'ghostel-copy-mode)
   ("w" #'ghostel-copy-all)
   ("y" #'ghostel-yank))

 (defun my-init--open-claude-in-emacs (dir &optional ask-name same-window)
   "Launch `claude' in DIR inside an Emacs buffer, using the `ghostel' terminal.
On Windows, `claude' runs in WSL.  Bash is login+interactive so that
~/.local/bin (where `claude' lives) is on PATH.  When `claude' exits, the
buffer falls back to an interactive bash instead of closing.
If ASK-NAME is non-nil, prompt for an optional session name, passed as
`claude --name'.  Remote Control is enabled in the session.
If SAME-WINDOW is non-nil, show the buffer in the selected window rather
than in another one.
Killing the buffer (or quitting Emacs) asks for confirmation as long as
the terminal is alive, since it ends the session."
   (unless (require 'ghostel nil t)
     (user-error "Package `ghostel' is not installed"))
   (let* ((dir (file-name-as-directory (expand-file-name dir)))
          (wsl-path (when *my-init--windows-p*
                      (or (executable-find "wsl.exe")
                          (user-error "Could not find wsl.exe")))))
     (when (file-remote-p dir)
       (user-error "Cannot launch claude in remote directory %s" dir))
     (let* ((claude-cmd (if ask-name
                            (my-init--claude-command-with-optional-name dir)
                          "claude --remote-control"))
            ;; COLORTERM: environment variables do not cross wsl.exe, and
            ;; claude would fall back to 256 colors.
            (bash-args (list "--login" "-i" "-c"
                             (format "export COLORTERM=truecolor; %s; exec bash --login -i"
                                     claude-cmd)))
            (buffer (generate-new-buffer
                     (format "*claude: %s*"
                             (file-name-nondirectory (directory-file-name dir))))))
       (with-current-buffer buffer
         (setq default-directory dir))
       ;; Display first: ghostel sizes the terminal to the window.
       (if same-window
           (pop-to-buffer-same-window buffer)
         (pop-to-buffer buffer))
       (if wsl-path
           (ghostel-exec buffer wsl-path
                         (append (list "--cd" dir "-e" "bash") bash-args))
         (ghostel-exec buffer "bash" bash-args))
       ;; After `ghostel-exec', whose major mode resets local variables:
       (with-current-buffer buffer
         (setq-local ghostel-query-before-killing t))
       (message "claude started in %s" dir))))

 (defun my/open-claude-in-emacs ()
   "Launch `claude' in the current window and directory, in an Emacs buffer.
Start in the directory of the current buffer (or of the dired buffer).
Prompts for an optional session name.
In the buffer: C-c C-e to select and copy as in any buffer, C-c C-j to
return to terminal input, C-c C-c to send C-c.
See `my-init--open-claude-in-emacs'."
   (interactive)
   (my-init--open-claude-in-emacs
    (if (or (buffer-file-name) (derived-mode-p 'dired-mode))
        (file-name-directory (or (buffer-file-name) default-directory))
      "~")
    t t))

 (defun quick-claude (&optional in-downloads)
   "Launch a new `claude' in the `claude-sandbox' local repo, from anywhere.
With prefix argument IN-DOWNLOADS (C-u), launch it in the Downloads
directory instead.
It opens in an Emacs buffer, without asking for a session name.
See `my-init--open-claude-in-emacs'."
   (interactive "P")
   (let ((dir (if in-downloads
                  *downloads-directory*
                (and *local-repos-directory*
                     (expand-file-name "claude-sandbox" *local-repos-directory*)))))
     (unless (and dir (file-directory-p dir))
       (user-error "%s directory not found: %s"
                   (if in-downloads "Downloads" "claude-sandbox") dir))
     (my-init--open-claude-in-emacs dir)))

 (global-set-key '[(f2)] #'quick-claude)

 ;; === wsl bash (Windows only: launching WSL from Windows Emacs)

 ;; to install WSL on Windows :
 ;;   [cmd] wsl.exe --install
 ;; then, to know available distributions:
 ;;   [cmd] wsl.exe --list --online
 ;; and to install one:
 ;;   [cmd] wsl.exe --install Ubuntu
 ;; then to update it:
 ;;   [wsl] sudo apt update && sudo apt full-upgrade

 (when *my-init--windows-p*
 (defun my-init--wslpath (windows-path)
   "Convert WINDOWS-PATH to its WSL equivalent (e.g. /mnt/c/...).
Invokes wsl.exe directly via `call-process' (no intermediate cmd.exe)
so that cmd metacharacters such as `&' or `|' in the path are not
interpreted by the shell. Returns the trimmed `wslpath' output, or an
empty string on failure."
   (with-temp-buffer
     (if (zerop (call-process "wsl.exe" nil t nil "wslpath" windows-path))
         (string-trim (buffer-string))
       "")))

 (defun my/open-wsl-shell-external ()
   "Open a visible WSL terminal (bash) window in the directory of the current buffer."
   (interactive)
   (let* ((dir (if (or (buffer-file-name) (derived-mode-p 'dired-mode))
                   (file-name-directory (or (buffer-file-name) default-directory))
                 (expand-file-name "~")))
          ;; Convert Windows path to WSL path (/mnt/c/Users/...)
          (wsl-dir (my-init--wslpath dir)))
     (message "wsl-dir = %s" wsl-dir)
     (if (and wsl-dir (not (string-empty-p wsl-dir)))
         ;; Use `cmd /C start` to open a visible terminal window
         (let ((proc (start-process
                      "wsl" nil
                      "cmd.exe" "/C" "start" "wsl.exe" "~"
                      "-e" "bash" "-c"
                      (format "cd '%s' && exec bash --login -i" wsl-dir))))
           (set-process-query-on-exit-flag proc nil)
           (message "Opened WSL shell in %s" wsl-dir))
       (let ((proc (start-process "wsl" nil "cmd.exe" "/C" "start" "wsl.exe")))
         (set-process-query-on-exit-flag proc nil)
         (message "Opened WSL shell in home directory.")))))

 (defun my/open-wsl-shell-in-wt-tab ()
   "Open a WSL bash session as a new tab in Windows Terminal.
If a `wt' window already exists, the tab is added to the most-recently-used
one (via `wt -w 0 nt'); otherwise Windows Terminal launches a new window."
   (interactive)
   (let* ((dir (if (or (buffer-file-name) (derived-mode-p 'dired-mode))
                   (file-name-directory (or (buffer-file-name) default-directory))
                 (expand-file-name "~")))
          (wsl-dir (my-init--wslpath dir)))
     (if (and wsl-dir (not (string-empty-p wsl-dir)))
         (let ((proc (start-process
                      "wt" nil
                      "cmd.exe" "/C" "start" "wt.exe"
                      "-w" "0" "nt"
                      "wsl.exe" "-e" "bash" "-c"
                      (format "cd '%s' && exec bash --login -i" wsl-dir))))
           (set-process-query-on-exit-flag proc nil)
           (message "Opened WSL tab in Windows Terminal at %s" wsl-dir))
       (let ((proc (start-process
                    "wt" nil
                    "cmd.exe" "/C" "start" "wt.exe" "-w" "0" "nt" "wsl.exe")))
         (set-process-query-on-exit-flag proc nil)
         (message "Opened WSL tab in Windows Terminal (home).")))))

 (defun my/open-wsl-claude-in-wt-tab ()
   "Open a WSL bash session as a new Windows Terminal tab and launch `claude' in it.
The tab starts in the directory of the current buffer (or of the dired
buffer), like `my/open-wsl-shell-in-wt-tab'.  Bash is login+interactive
so that ~/.local/bin (where `claude' lives) is on PATH.  When `claude'
exits, the tab falls back to an interactive bash instead of closing.
Prompts for an optional session name, passed as `claude --name'.
Remote Control is enabled in the session."
   (interactive)
   (let* ((dir (if (or (buffer-file-name) (derived-mode-p 'dired-mode))
                   (file-name-directory (or (buffer-file-name) default-directory))
                 (expand-file-name "~")))
          (claude-cmd (my-init--claude-command-with-optional-name dir))
          (wsl-dir (my-init--wslpath dir)))
     (when (string-empty-p wsl-dir)
       (user-error "Could not convert %s into a WSL path" dir))
     (let ((proc (start-process
                  "wt" nil
                  "cmd.exe" "/C" "start" "wt.exe"
                  "-w" "0" "nt"
                  "wsl.exe" "-e" "bash" "--login" "-i" "-c"
                  ;; No `;' here: wt.exe treats it as its own subcommand
                  ;; separator (even inside a quoted argument) and would open
                  ;; a second, broken tab.  `|| true &&' chains instead.
                  ;; POSIX single-quoting: ' inside the path becomes '\''
                  (format "cd '%s' && %s || true && exec bash --login -i"
                          (replace-regexp-in-string "'" "'\\\\''" wsl-dir)
                          claude-cmd))))
       (set-process-query-on-exit-flag proc nil)
       (message "Opened WSL tab with claude in Windows Terminal at %s" wsl-dir))))

 (defun my--wsl-comint-preoutput-filter (output)
   "Filter to handle WSL output."
   (replace-regexp-in-string "\r" "" output))

 (defun my/open-wsl-shell-in-emacs ()
   "Open WSL Bash inside an Emacs comint buffer with UTF-8 encoding, starting in the current buffer's directory, and avoiding CR issues.
The prompt is 'fake' and is not updated with successive 'cd'."
   (interactive)

   (let* ((win-dir (if (or (buffer-file-name) (derived-mode-p 'dired-mode))
                       (file-name-directory (or (buffer-file-name) default-directory))
                     (expand-file-name "~")))
          ;; Convert Windows path to WSL path
          (wsl-dir (my-init--wslpath (expand-file-name win-dir)))
          (buffer-name (generate-new-buffer-name "*WSL*"))
          (coding-system-for-read 'utf-8-unix)
          (coding-system-for-write 'utf-8-unix)
          (wsl-path (or (executable-find "wsl.exe")
                        (user-error "Could not find wsl.exe"))))

     (with-current-buffer (get-buffer-create buffer-name)
       (setq default-directory win-dir)
       (comint-mode)
       (add-hook 'comint-preoutput-filter-functions 
                 'my--wsl-comint-preoutput-filter nil t)
       (let ((proc (make-process
                    :name "WSL"
                    :buffer (current-buffer)
                    :command (list wsl-path "bash" "-i")
                    :coding 'utf-8-unix
                    :connection-type 'pipe
                    :filter 'comint-output-filter)))
         (set-process-query-on-exit-flag proc nil)
         (when (and proc wsl-dir)
           (sit-for 1)
           (process-send-string proc (format "cd '%s'\n" wsl-dir))
           (sit-for 0.3)
           ;; Configure bash to always show prompt
           (process-send-string proc "export PROMPT_COMMAND='echo -n \"[WSL:$(pwd)]$ \"'\n")
           (sit-for 0.2)
           (process-send-string proc "\n")))
       (pop-to-buffer (current-buffer))
       (goto-char (point-max))
       (message "WSL (comint) started in %s" win-dir))))

 (defun my/open-wsl-shell-in-emacs--eat ()
   "Open WSL bash inside an Emacs buffer using `eat' (pure-elisp terminal
emulator), starting in the current buffer's directory.

Unlike `my/open-wsl-shell-in-emacs' (comint-based, dumb terminal),
this supports full-screen TUI programs such as `claude', `htop',
`vim', `less', `top', etc."
   (interactive)
   (unless (require 'eat nil t)
     (user-error "Package `eat' is not installed"))
   (let* ((win-dir (if (or (buffer-file-name) (derived-mode-p 'dired-mode))
                       (file-name-directory (or (buffer-file-name) default-directory))
                     (expand-file-name "~")))
          (wsl-path (or (executable-find "wsl.exe")
                        (user-error "Could not find wsl.exe")))
          (buffer (generate-new-buffer "*WSL (eat)*")))
     ;; `wsl.exe --cd <win-dir>' starts inside the corresponding Linux
     ;; path (handles `/mnt/c/...' translation for us).
     ;;
     ;; The rest of the command chain exists because wsl.exe, when
     ;; spawned from `make-process' (i.e. without a real Windows
     ;; console), does NOT forward Emacs's ConPTY into WSL as a Linux
     ;; pty — bash inside WSL sees stdin as a pipe, `isatty(0)' is
     ;; false, readline never activates, and there is no echo or line
     ;; editing (confirmed: `tty' returns "not a tty" in this mode).
     ;; To work around that we use `script -qfc CMD /dev/null', which
     ;; allocates a fresh pty on the Linux side and runs CMD inside it.
     ;; (`script' is part of util-linux and present on all
     ;; Debian/Ubuntu WSL distributions by default.  `-q' suppresses
     ;; "Script started" banners, `-f' flushes output after each write
     ;; so typing feels live, `/dev/null' discards the typescript file.)
     ;;
     ;; Inside the new pty we reset TERMINFO and TERM: eat exports
     ;; TERM=eat-truecolor and TERMINFO=<Windows-path> into the child's
     ;; environment, and WSL ncurses cannot read a Windows terminfo
     ;; directory.  Clearing TERMINFO and forcing TERM=xterm-256color
     ;; gives readline a terminfo entry it can find, at the cost of a
     ;; few eat-specific color/cursor extensions.
     (with-current-buffer buffer
       (setq default-directory win-dir)
       (eat-mode)
       (eat-exec buffer "WSL" wsl-path nil
                 (list "--cd" win-dir "--"
                       "script" "-qfc"
                       "env -u TERMINFO TERM=xterm-256color LANG=C.UTF-8 bash --login -i"
                       "/dev/null"))
       ;; Force UTF-8 on the *input* side of the child process so chars
       ;; like `é' go as UTF-8 (0xC3 0xA9), not as a single Latin-1 /
       ;; CP1252 byte (0xE9).  Leave output coding alone — eat decodes
       ;; raw bytes itself and would break if we touched it.  The
       ;; `LANG=C.UTF-8' in the exec line above is the matching fix on
       ;; the bash side: without a UTF-8 locale, readline renders
       ;; bytes >= 0x80 as `\NNN' octal escapes regardless of what we
       ;; send.
       (when-let* ((proc (get-buffer-process buffer)))
         (set-process-coding-system
          proc
          (car (process-coding-system proc))
          'utf-8-unix)))
     (pop-to-buffer buffer)
     (message "WSL (eat) started in %s" win-dir))) ) ; end of when *my-init--windows-p* for wsl

 ;; === Linux shell functions

 (when *my-init--linux-p*
   (defun my/open-terminal-external ()
     "Open an external terminal in the current directory."
     (interactive)
     (let ((dir (if (or (buffer-file-name) (derived-mode-p 'dired-mode))
                    (file-name-directory (or (buffer-file-name) default-directory))
                  (expand-file-name "~"))))
       (start-process "terminal" nil "x-terminal-emulator" "--working-directory" dir)
       (message "External terminal opened in %s" dir)))

   (defun my/open-bash-in-emacs ()
     "Open a bash shell inside an Emacs buffer."
     (interactive)
     (let* ((default-dir (if (or (buffer-file-name) (derived-mode-p 'dired-mode))
                             (file-name-directory (or (buffer-file-name) default-directory))
                           (expand-file-name "~")))
            (buf-name (generate-new-buffer-name (format "*bash: %s*" (abbreviate-file-name default-dir)))))
       (let ((default-directory default-dir))
         (shell buf-name)
         (message "bash started in %s" default-dir))))

   (defun my/open-bash-in-emacs--eat ()
     "Open a bash shell inside an Emacs buffer using `eat' (pure-elisp
terminal emulator), starting in the current buffer's directory.

Unlike `my/open-bash-in-emacs' (comint-based, dumb terminal), this
supports full-screen TUI programs such as `claude', `htop', `vim',
`less', `top', etc.

We launch bash via `/usr/bin/env -u TERMINFO TERM=xterm-256color'
and with `--login -i' so that:
 - eat's `TERM=eat-truecolor' (which most `.bashrc' color-prompt
   case-branches do not recognize) is replaced with the widely-handled
   `xterm-256color', giving the same colored PS1 as a native WSL
   terminal;
 - eat's `TERMINFO' pointing at an Emacs-side terminfo dir is
   unset (harmless for xterm-256color, which ncurses finds system-wide);
 - the shell is both login and interactive, so `.bash_profile' and
   `.bashrc' both run (matching how `wsl.exe' starts bash)."
     (interactive)
     (unless (require 'eat nil t)
       (user-error "Package `eat' is not installed"))
     (let* ((default-dir (if (or (buffer-file-name) (derived-mode-p 'dired-mode))
                             (file-name-directory (or (buffer-file-name) default-directory))
                           (expand-file-name "~")))
            (buffer (generate-new-buffer "*bash (eat)*")))
       (with-current-buffer buffer
         (setq default-directory default-dir)
         (eat-mode)
         (eat-exec buffer "bash" "/usr/bin/env" nil
                   '("-u" "TERMINFO" "TERM=xterm-256color"
                     "bash" "--login" "-i")))
       (pop-to-buffer buffer)
       (message "bash (eat) started in %s" default-dir))))

 ;; === WSL shell functions (from inside WSL)

 (when *my-init--wsl-p*
   (defun my/open-wsl-shell-external-from-wsl ()
     "Open an external WSL terminal window in the directory of the current buffer.
Uses `cmd.exe /C start wsl.exe --cd DIR' so Windows spawns a new console
and WSL starts inside DIR (accepts Linux or Windows paths)."
     (interactive)
     (let* ((dir (if (or (buffer-file-name) (derived-mode-p 'dired-mode))
                     (file-name-directory (or (buffer-file-name) default-directory))
                   (expand-file-name "~")))
            (cmd-exe (or (executable-find "cmd.exe")
                         "/mnt/c/Windows/System32/cmd.exe")))
       (unless (file-executable-p cmd-exe)
         (user-error "Could not find cmd.exe to launch external WSL terminal"))
       (let ((proc (start-process "wsl-term" nil
                                  cmd-exe "/C" "start" "wsl.exe" "--cd" dir)))
         (set-process-query-on-exit-flag proc nil)
         (message "External WSL terminal opened in %s" dir))))

   (defun my/open-wsl-claude-in-wt-tab-from-wsl ()
     "Open a new Windows Terminal tab running WSL bash and launch `claude' in it.
WSL counterpart of `my/open-wsl-claude-in-wt-tab' (Windows Emacs).  The tab
starts in the directory of the current buffer (or of the dired buffer),
passed to `wsl.exe --cd' as a Linux path, so no path conversion is needed.
`wt.exe' is called directly through WSL interop (no cmd.exe, which would
complain about a UNC current directory).  When `claude' exits, the tab
falls back to an interactive bash instead of closing.
Prompts for an optional session name, passed as `claude --name'.
Remote Control is enabled in the session."
     (interactive)
     (let* ((dir (expand-file-name
                  (if (or (buffer-file-name) (derived-mode-p 'dired-mode))
                      (file-name-directory (or (buffer-file-name) default-directory))
                    "~")))
            (claude-cmd (my-init--claude-command-with-optional-name dir))
            (wt-exe (or (executable-find "wt.exe")
                        (user-error "Could not find wt.exe (Windows Terminal) on PATH"))))
       (let ((proc (start-process
                    "wt" nil
                    wt-exe "-w" "0" "nt"
                    "wsl.exe" "--cd" dir
                    "-e" "bash" "--login" "-i" "-c"
                    ;; No `;' here: wt.exe treats it as its own subcommand
                    ;; separator (even inside a quoted argument) and would
                    ;; open a second, broken tab.
                    (concat claude-cmd " || true && exec bash --login -i"))))
         (set-process-query-on-exit-flag proc nil)
         (message "Opened WSL tab with claude in Windows Terminal at %s" dir)))))

 ;; === open WSL bashrc
 ;; TIP: when you edited .bashrc from Windows, it saved the file with
 ;; \r\n line endings instead of Unix \n, which breaks bash.
 ;; Fix it with this one command in WSL:
 ;;   sed -i 's/\r//' ~/.bashrc

 (defun my/open-wsl-bashrc ()
   "Open the WSL .bashrc file for editing."
   (interactive)
   (unless *my-init--wsl-p*
     (user-error "This command is only available when Emacs is running under WSL"))
   (let ((bashrc (bound-and-true-p *wsl-bashrc-path*)))
     (unless bashrc
       (user-error "Variable *wsl-bashrc-path* is not set (check personal--directories-and-files-and-constants.el)"))
     (unless (my-init--file-exists-p bashrc)
       (user-error "WSL .bashrc not found at %s" bashrc))
     (find-file bashrc)))

 ;; === hydra

 (cond
  (*my-init--windows-p*
   (defhydra hydra-shells (:exit t :hint nil)
     "
^Shells hydra:
^-------------

eshell :     [e] in buffer
cmd shell :  [c] external or [d] in buffer
powershell : [p] external or [o] in buffer
msys2 :      [m] external or [y] in buffer
git bash :   [g] external or [i] in buffer (Windows native equivalents)
wsl shell :  [w] external, [n] external as Windows Terminal tab,
             [s] in buffer (comint) or [a] in buffer (eat, supports TUIs)
claude :     [l] WSL Windows Terminal tab or [k] in buffer (both with Remote Control)
             <f2> or M-x quick-claude from anywhere: in buffer, in claude-sandbox (C-u: in Downloads)
"
     ("a" #'my/open-wsl-shell-in-emacs--eat)
     ("c" #'my/open-cmd-shell-external)
     ("d" #'my/open-cmd-shell-in-emacs)
     ("e" #'eshell)
     ("i" #'my/open-git-bash-in-emacs)
     ("k" #'my/open-claude-in-emacs)
     ("l" #'my/open-wsl-claude-in-wt-tab)
     ("g" #'my/open-git-bash-external)
     ("n" #'my/open-wsl-shell-in-wt-tab)
     ("o" #'my/open-powershell-in-emacs)
     ("m" #'my/open-msys2-external)
     ("p" #'my/open-powershell-external)
     ("s" #'my/open-wsl-shell-in-emacs)
     ("w" #'my/open-wsl-shell-external)
     ("y" #'my/open-msys2-in-emacs)))
  (*my-init--wsl-p*
   (defhydra hydra-shells (:exit t :hint nil)
     "
^Shells hydra:
^-------------

eshell :       [e] in buffer
bash :         [b] in buffer (comint) or [a] in buffer (eat, supports TUIs)
WSL terminal : [t] external (via Windows)
claude :       [l] Windows Terminal tab or [k] in buffer (both with Remote Control)
               <f2> or M-x quick-claude from anywhere: in buffer, in claude-sandbox (C-u: in Downloads)
bashrc :       [r] open WSL .bashrc
"
     ("a" #'my/open-bash-in-emacs--eat)
     ("b" #'my/open-bash-in-emacs)
     ("e" #'eshell)
     ("k" #'my/open-claude-in-emacs)
     ("l" #'my/open-wsl-claude-in-wt-tab-from-wsl)
     ("r" #'my/open-wsl-bashrc)
     ("t" #'my/open-wsl-shell-external-from-wsl)))
  (t
   (defhydra hydra-shells (:exit t :hint nil)
     "
^Shells hydra:
^-------------

eshell :  [e] in buffer
bash :    [b] in buffer (comint) or [a] in buffer (eat, supports TUIs)
terminal: [t] external
"
     ("a" #'my/open-bash-in-emacs--eat)
     ("b" #'my/open-bash-in-emacs)
     ("e" #'eshell)
     ("t" #'my/open-terminal-external))))

 ) ; end of init section



;;; end of init--shells.el
