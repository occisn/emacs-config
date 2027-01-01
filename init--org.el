;;; -*- lexical-binding: t; byte-compile-warnings: (not docstrings docstrings-wide) -*-

;;; ===
;;; ====================
;;; ===== ORG-MODE =====
;;; ====================

(my-init--with-duration-measured-section
 t
 "org-mode A"

 ;; to unindent :
 ;; unfold then deselect all
 ;; then C-x C-i LEFT LEFT LEFT LEFT...
 ;; see https://stackoverflow.com/questions/22388868/how-can-i-indent-a-paragraph-of-plain-text-in-emacs-org-mode

 (setq org-startup-indented nil)


 (setq org-modules nil) ; Stop Org from loading any default extra modules
 ;; 44% of the org-mode start-up time was spent on org-load-modules-maybe
 ;; org-modules was containig (ol-doi ol-w3m ol-bbdb ol-bibtex ol-docview ol-gnus ol-info ol-irc ol-mhe ol-rmail ol-eww)

 
 ) ; end of init section



(my-init--with-duration-measured-section 
 t 
 "org-mode C1"
 
 ;; Highlight bold, etc:
 (defvar org-emphasis-alist) ; to avoid compilation warning
 (with-eval-after-load 'org
   (if (my-init--dark-background-p)
       (add-to-list 'org-emphasis-alist '("*" (bold :foreground "yellow")))
     (add-to-list 'org-emphasis-alist '("*" (bold :foreground "blue"))))
   ;; ref: https://github.com/syl20bnr/spacemacs/blob/develop/doc/FAQ.org#why-do-some-of-my-org-related-settings-cause-problems
   )
 
 ;; do not deleted invisible text:
 (setq-default org-catch-invisible-edits 'smart) 

 ;; enable syntax highlighting for powershell source blocks
 (with-eval-after-load 'org
   (add-to-list 'org-src-lang-modes '("powershell" . powershell)))

 ;; disable C-TAB in org-mode so that this key binding could be used
 ;; to change tab
 (with-eval-after-load 'org
   (define-key org-mode-map [(control tab)] nil)
   ;; https://stackoverflow.com/questions/4333467/override-ctrl-tab-in-emacs-org-mode
   )
 
 (declare-function org-occur "org")
 ;; the above to avoid:
 ;;  the function ‘org-occur’ might not be defined at runtime.
 (defun my/org-occur-and-hide-content ()
   "Interactively call `org-occur' and hide body lines after."
   (interactive)
   (call-interactively #'org-occur)
   (outline-hide-body))
 ;; source: https://emacs.stackexchange.com/questions/53208/show-headings-only-in-sparse-tree
 ) ; end of init section

(my-init--with-duration-measured-section 
 t 
 "org-mode C2 (embedded images)"

 ;; C-c C-x C-v to make images appear

 ;; images:
 (setq org-startup-with-inline-images nil)

 (declare-function org-insert-link "org")
 (with-eval-after-load 'org
   (defun my/paste-image-from-clipboard-as-link ()
     "Paste image from clipboard to the current org-mode buffer as link. The image itself is pasted into the directory of the org file."
     (interactive)
     (unless (derived-mode-p 'org-mode)
       (error "Trying to paste image from clipboard while not in org-mode"))
     (let* (
            ;; Ask for sub-directory name ; if "pics" already exists, propose it as default
            (subdirectory-name
             (if (file-directory-p (concat default-directory "pics/"))
                 (read-string "Subdirectory: " "pics")
               (read-string "Subdirectory: ")))
            (subdirectory-path
             (if (string= "" subdirectory-name)
                 default-directory
               (let ((res (concat default-directory subdirectory-name "/")))
                 (unless (file-directory-p res)
                   (make-directory res)
                   (message "Creating directory \"%s\" within %s" subdirectory-name default-directory))
                 res)))
            ;; Ask for file name:
            (file-short-name (concat
                              (read-string "File name without date-hour completion and suffix (default:pic): " nil nil "pic")
                              (format-time-string "_%Y%m%d_%H%M%S")
                              ".png"))
            ;; Build destination path:
            (destination-file-with-path (concat subdirectory-path file-short-name)))
       ;; Paste to file:
       (my-init--clipboard-image-to-file destination-file-with-path)
       ;; Add link:
       (org-insert-link t (concat "file:" destination-file-with-path))
       ;; (org-display-inline-images)
       (message "Image pasted as link to %s -- C-c C-x C-v to show or hide images in the buffer"
                (file-relative-name destination-file-with-path))))) ; end of defun
 ) ; end of init section

(my-init--with-duration-measured-section 
 t 
 "org-mode C3 (embedded LaTeX)"

 ;; Highlight LaTeX:
 ;; (setq org-highlight-latex-and-related '(latex)) ; attention, peut ralentir considérablement org-mode ; see notes
 ;; Then inline latex like $y=mx+c$ will appear in a different colour in an org-mode file to help it stand out.

 ;; C-c C-x C-l (org-latex-preview) to preview forms as:
 ;;   $\int_a^b x^2\mathrm{d}x$
 ;;   If $a^2=b$ and \( b=2 \), then the solution must be either $$ a=+\sqrt{2} $$ or \[ a=-\sqrt{2} \].
 ;; C-u C-x C-x C-l to cancel preview

 ;; works also with complete LaTeX environments
 ;;    \begin{equation}
 ;;    y=a+b
 ;;    \end{equation}

 ;; In order formulas to be visible as soon as the document is open:
 ;; # + STARTUP: latexpreview

 ;; In order formulas to be visible at each save,
 ;; add at the end of the document with a # and a space before each line:
 ;;    L ocal variables:
 ;;    a fter-save-hook: org-preview-latex-fragment
 ;;    e nd:
 ;; See https://emacs.stackexchange.com/questions/38198/automatically-preview-latex-in-org-mode-as-soon-as-i-finish-typing
 ) ; end of init section

(my-init--with-duration-measured-section 
 t
 "org-mode C4 (agenda)"

 (define-key global-map "\C-ca" 'org-agenda)

 (defun my/org-agenda-switch-to-perso-file ()
   (interactive)
   (find-file *F10-file-perso*))
 
 ) ; end of init section

(my-init--with-duration-measured-section 
 t
 "org-mode D (babel and source blocks)"

 ;; Babel languages are loaded one by one, when a block is first executed.
 ;; (emacs-lisp is loaded by Org itself)
 
 (defvar org-babel-load-languages)      ; to avoid compilation warning
 (declare-function org-babel-get-src-block-info "ob-core")
 (declare-function org-babel-do-load-languages "org")

 (defvar *my-init--org-babel-languages*
   '(("C" . C) ("C++" . C) ("cpp" . C) ("D" . C)
     ("calc" . calc)
     ("eshell" . eshell)
     ("gnuplot" . gnuplot)
     ("latex" . latex)
     ("lisp" . lisp)
     ("maxima" . maxima)
     ("python" . python)
     ("R" . R))
   "Alist of (BLOCK-LANGUAGE . BABEL-LANGUAGE).
BLOCK-LANGUAGE is the name after `#+BEGIN_SRC'; the code to execute it is
in the library `ob-BABEL-LANGUAGE'.")

 (defun my-init--org-babel-load-language-of-block (&optional _arg info &rest _)
   "Load the Babel language of the block about to be executed, if necessary.
INFO is the block information, as in `org-babel-execute-src-block'."
   (let* ((block-language (car (or info (org-babel-get-src-block-info t))))
          (language (cdr (assoc block-language *my-init--org-babel-languages*))))
     (when (and language
                (not (alist-get language org-babel-load-languages)))
       (message "Preparing org-mode babel for %s..." language)
       (org-babel-do-load-languages
        'org-babel-load-languages
        (cons (cons language t) org-babel-load-languages)))))

 (advice-add 'org-babel-execute-src-block
             :before #'my-init--org-babel-load-language-of-block)

 ;; source blocks:
 (declare-function org-babel-mark-block "org") ; to avoid compilation warning
 (declare-function org-babel-goto-src-block-head "org") ; to avoid compilation warning
 (declare-function org-hide-block-toggle "org") ; ; to avoid compilation warning
 (with-eval-after-load 'org
   (defun my/copy-block ()
     (interactive)
     (call-interactively 'set-mark-command) ; sets mark A
     (org-babel-mark-block)  ; mark (select) src block = C-c C-v C-M-h
     (kill-new (buffer-substring (region-beginning) (region-end))) ; copy region
     (deactivate-mark)                      ; suppress highlighting
     (setq current-prefix-arg '(4))         ; C-u
     (call-interactively 'set-mark-command) ; to end of region
     (setq current-prefix-arg '(4))
     (call-interactively 'set-mark-command) ; to mark A
     (org-babel-goto-src-block-head)        ; go to beginning of block
     (org-fold-hide-block-toggle)           ; fold block
     ;; ‘org-hide-block-toggle’ is an obsolete function (as of 9.6); use ‘org-fold-hide-block-toggle’ instead.
     (message "src block copied to clipboard, and folded")))
 ;; ‘org-hide-block-toggle’ is an obsolete function (as
 ;;    of 9.6); use ‘org-fold-hide-block-toggle’ instead.

 ) ; end of init section

(my-init--with-duration-measured-section
 t
 "org-mode E (copy block)"

 (defun my/org-copy-link-or-inline-code-or-verbatim-or-block ()
   "Copy link, inline code between = or ~ signs in org-mode, or content of org block.
Fallback : current word.
(v2, available in occisn/emacs-utils GitHub repository)"
   (interactive)
   (let ((found nil))
     
     ;; (1) inline code?
     (let ((start-pos (point)))
       (save-excursion
         ;; Find the opening = before cursor
         (when (re-search-backward "=" (line-beginning-position) t)
           (let ((open-pos (point)))
             (goto-char start-pos)
             (when (re-search-forward "=" (line-end-position) t)
               (let ((close-pos (point)))
                 (when (and (> start-pos open-pos) (< start-pos close-pos))
                   (let ((content (buffer-substring-no-properties (1+ open-pos) (1- close-pos))))
                     (when (and (> (length content) 0)
                                (not (string-match-p "\n" content)))
                       (kill-new content)
                       (setq found t)
                       (message "Copied inline code: %s" content))))))))))
     
     ;; (2) inline verbatim?
     (unless found
       (let ((start-pos (point)))
         (save-excursion
           ;; Find the opening = before cursor
           (when (re-search-backward "~" (line-beginning-position) t)
             (let ((open-pos (point)))
               (goto-char start-pos)
               (when (re-search-forward "~" (line-end-position) t)
                 (let ((close-pos (point)))
                   (when (and (> start-pos open-pos) (< start-pos close-pos))
                     (let ((content (buffer-substring-no-properties (1+ open-pos) (1- close-pos))))
                       (when (and (> (length content) 0)
                                  (not (string-match-p "\n" content)))
                         (kill-new content)
                         (setq found t)
                         (message "Copied inline verbatim: %s" content)))))))))))
     
     ;; (3) org block?
     (unless found
       (let ((content-begin nil)
             (content-end nil)
             (element (org-element-context)))
         ;; (message "element = %s" element)
         ;; (message "(org-element-type element) = %s" (org-element-type element))
         (while (and element
                     (not (memq (org-element-type element)
                                '(src-block example-block export-block quote-block verse-block center-block special-block comment-block))))
           ;; (message "element = %s" element)
           ;; (message "(org-element-type element) = %s" (org-element-type element))
           (setq element (org-element-property :parent element)))
         (when element
           (save-excursion
             (goto-char (org-element-property :begin element))
             (forward-line 1)
             (setq content-begin (point))
             (re-search-forward "^#\\+END_" (org-element-property :end element) t)
             (beginning-of-line)
             (setq content-end (point))
             (kill-ring-save content-begin content-end)
             (setq found t)
             (message "Org block content copied.")))))

     ;; (4) Link in org-mode ?
     (unless found
       (let ((url (thing-at-point 'url t)))
         (when url
           (setq found t)
           (kill-new url)
           (message "Copied link: %s" url))))

     ;; (5) Word ?
     (unless found
       (setq found (my/copy-word)))
     
     (unless found
       (message "No word, link, inline code, verbatim text or block found at point."))))

 (with-eval-after-load 'org
   (define-key org-mode-map (kbd "C-c c") #'my/org-copy-link-or-inline-code-or-verbatim-or-block))

 ) ; end of init section

(my-init--with-duration-measured-section
 t
 "org-mode F (copy to clipboard with format conversion)"

 (when (and *my-init--linux-p* (not (executable-find "xclip")))
   (my-init--warning "!! xclip not found in PATH (needed for org clipboard HTML copy/paste)"))

 (defun my/org-copy-region-ready-to-be-pasted-into-Word-Teams-Thunderbird-Gmail ()
   "Export Org-mode region to Windows CF_HTML clipboard format (including StartHTML, EndHTML, StartFragment, EndFragment markers).
Clipboard can be pasted into Microsoft Word, Microsoft Teams, Thunderbird and Gmail.
(v1 as of 2025-10-28, available in occisn/emacs-utils GitHub repository)"
   (interactive)
   (unless (or *my-init--windows-p* *my-init--linux-p*)
     (user-error "Clipboard export not supported on this platform"))
   (if (not (use-region-p))
       (message "No active region to export")
     (let* ((region-start (region-beginning))
            (region-end (region-end))
            (html-body (org-export-string-as
                        (buffer-substring region-start region-end)
                        'html t '(:with-toc nil
                                            :html-postamble nil
                                            :preserve-breaks t))))

       ;; Extract body content and replace <p> tags with <br>
       (setq html-body
             (with-temp-buffer
               (insert html-body)
               (goto-char (point-min))
               (if (re-search-forward "<body[^>]*>\\(\\(.\\|\n\\)*\\)</body>" nil t)
                   (match-string 1)
                 html-body)))

       ;; Replace paragraph tags with line breaks
       (setq html-body
             (replace-regexp-in-string "<p[^>]*>" "" html-body))
       (setq html-body
             (replace-regexp-in-string "</p>" "<br>" html-body))

       (cond
        ;; === Windows: CF_HTML via PowerShell ===
        (*my-init--windows-p*
         (let* ((html-fragment (concat "<!--StartFragment-->" html-body "<!--EndFragment-->"))
                (html-full (concat "<html>\n<body>\n" html-fragment "\n</body>\n</html>"))
                (header "Version:0.9\nStartHTML:%010d\nEndHTML:%010d\nStartFragment:%010d\nEndFragment:%010d\n")
                (header-length (length (format header 0 0 0 0)))
                (start-html header-length)
                (end-html (+ start-html (string-bytes html-full)))
                (start-fragment (+ start-html
                                   (string-bytes (substring html-full 0 (string-match "<!--StartFragment-->" html-full)))
                                   (string-bytes "<!--StartFragment-->")))
                (end-fragment (+ start-html (string-bytes (substring html-full 0 (string-match "<!--EndFragment-->" html-full)))))
                (cf-html (concat (format header start-html end-html start-fragment end-fragment)
                                 html-full)))
           (let ((temp-file (make-temp-file "cf-html-" nil ".txt")))
             (with-temp-file temp-file
               (set-buffer-file-coding-system 'utf-8-unix)
               (insert cf-html))
             (call-process "powershell.exe" nil nil nil
                           "-Command"
                           (format "$content = Get-Content -Path '%s' -Raw -Encoding UTF8; Add-Type -AssemblyName System.Windows.Forms; $data = New-Object System.Windows.Forms.DataObject; $bytes = [System.Text.Encoding]::UTF8.GetBytes($content); $stream = New-Object System.IO.MemoryStream(,$bytes); $data.SetData('HTML Format', $stream); [System.Windows.Forms.Clipboard]::SetDataObject($data, $true); $stream.Close()"
                                   (replace-regexp-in-string "/" "\\\\" temp-file)))
             (delete-file temp-file)
             (message "Region copied as CF_HTML to clipboard"))))

        ;; === Linux: HTML via xclip ===
        (*my-init--linux-p*
         (unless (executable-find "xclip")
           (user-error "xclip not found — install with: sudo apt install xclip"))
         (let ((html-full (concat "<html><body>" html-body "</body></html>")))
           (with-temp-buffer
             (insert html-full)
             (call-process-region (point-min) (point-max)
                                  "xclip" nil nil nil
                                  "-selection" "clipboard"
                                  "-t" "text/html"))
           (message "Region copied as HTML to clipboard via xclip")))))))
 
 ) ; end of init section

(my-init--with-duration-measured-section
 t
 "org-mode G (copy/paste from clipboard with format conversion)"

 (defconst *my-init--powershell-read-clipboard-html*
   (concat
    ;; write in UTF-8, otherwise accents are damaged
    "[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false; "
    "Add-Type -AssemblyName System.Windows.Forms; "
    "$t = [System.Windows.Forms.Clipboard]::GetText([System.Windows.Forms.TextDataFormat]::Html); "
    ;; HTML is in UTF-8 in the clipboard, but GetText may read it with the
    ;; Windows encoding (é becomes Ã©): in that case, and only in that case, repair
    "$ansi = [System.Text.Encoding]::Default; "
    "$bytes = $ansi.GetBytes($t); "
    "if ($ansi.GetString($bytes) -ceq $t) { "
    "try { $t = (New-Object System.Text.UTF8Encoding $false, $true).GetString($bytes) } catch { } }; "
    "[Console]::Out.Write($t)")
   "PowerShell command which writes the HTML content of the clipboard, in UTF-8.")

 (defun my-init--clipboard-html ()
   "Return the HTML content of the clipboard, or an empty string.
On Windows uses CF_HTML via PowerShell; on Linux uses xclip.
Windows adds technical information around the content: only the part
between the StartFragment and EndFragment markers is returned."
   (unless (or *my-init--windows-p* *my-init--linux-p*)
     (user-error "Clipboard HTML paste not supported on this platform"))
   (when (and *my-init--linux-p* (not (executable-find "xclip")))
     (user-error "xclip not found — install with: sudo apt install xclip"))
   (let* ((html
           (with-temp-buffer
             (if *my-init--windows-p*
                 (let ((coding-system-for-read 'utf-8-dos))
                   (call-process "powershell.exe" nil t nil "-NoProfile" "-Command"
                                 *my-init--powershell-read-clipboard-html*))
               (let ((coding-system-for-read 'utf-8))
                 (call-process "xclip" nil '(t nil) nil
                               "-selection" "clipboard"
                               "-t" "text/html" "-o")))
             (buffer-string)))
          (start-marker "<!--StartFragment-->")
          (start (string-search start-marker html))
          (end (string-search "<!--EndFragment-->" html)))
     (if (and start end)
         (substring html (+ start (length start-marker)) end)
       html)))

 (defun my/paste-clipboard-as-raw-html ()
   "Insert raw HTML from clipboard into current buffer, with visible tags.
On Windows uses CF_HTML via PowerShell; on Linux uses xclip.
Requires my-init--clipboard-html."
   (interactive)
   (let ((html (my-init--clipboard-html)))
     (if (string-empty-p (string-trim html))
         (message "No HTML content in clipboard")
       (insert html))))

 (defun my/html-to-org (html)
   "Convert HTML string to org-mode format."
   (require 'dom)
   (require 'mm-url) ; for `mm-url-decode-entities-string'
   (with-temp-buffer
     (insert html)
     (let* ((case-fold-search t)
            (convert (lambda (regexp function)
                       "Replace each match of REGEXP by the result of FUNCTION."
                       (goto-char (point-min))
                       (while (re-search-forward regexp nil t)
                         (replace-match (save-match-data (funcall function)) t t))))
            (on-one-line (lambda (string)
                           "Return STRING without paragraphs and line breaks."
                           (string-trim
                            (replace-regexp-in-string
                             "</?\\(?:p\\|br\\|div\\)\\(?:[ \t/][^>]*\\)?>" " " string))))
            (emphasize (lambda (mark)
                         "Put MARK around the 1st group of the match, but not around its outer spaces."
                         (let ((text (match-string 1)))
                           (if (string-match "\\`\\([ \t]*\\)\\(.*?\\)\\([ \t]*\\)\\'" text)
                               (let ((before (match-string 1 text))
                                     (core (match-string 2 text))
                                     (after (match-string 3 text)))
                                 (if (string-empty-p core)
                                     text
                                   (concat before mark core mark after)))
                             text))))
            (characters (make-hash-table :test #'equal))
            (decode-entity (lambda (entity)
                             "Return the character(s) of ENTITY, such as &eacute;."
                             (or (gethash entity characters)
                                 (puthash entity
                                          (if (libxml-available-p)
                                              (with-temp-buffer
                                                (insert "<p>" entity "</p>")
                                                (dom-texts (libxml-parse-html-region
                                                            (point-min) (point-max))
                                                           ""))
                                            ;; knows fewer entities
                                            (mm-url-decode-entities-string entity))
                                          characters)))))

       ;; Comments, and elements whose content is not text
       (dolist (limits '(("<!--" . "-->") ("<style\\b" . "</style>")
                         ("<script\\b" . "</script>") ("<title\\b" . "</title>")))
         (goto-char (point-min))
         (while (re-search-forward (car limits) nil t)
           (let ((start (match-beginning 0)))
             (when (re-search-forward (cdr limits) nil 'move)
               (delete-region start (point))))))

       ;; In HTML, an end of line is only a space, except in preformatted text
       (goto-char (point-min))
       (while (re-search-forward "<pre\\b[^>]*>" nil t)
         (let ((end (save-excursion (if (re-search-forward "</pre>" nil t)
                                        (copy-marker (match-beginning 0))
                                      (point-max-marker)))))
           (while (re-search-forward "[\n ]" end t)
             (replace-match (if (string= (match-string 0) "\n") "<br>" "\u00a0") t t))))
       (funcall convert "[ \t]*\n[ \t\n]*" (lambda () " "))

       ;; Tables: each cell on one line
       (funcall convert "<t[dh]\\(?:[ \t][^>]*\\)?>\\(.*?\\)</t[dh]>[ 	]*"
                (lambda () (concat (funcall on-one-line (match-string 1)) " | ")))
       (funcall convert "<tr\\(?:[ \t][^>]*\\)?>[ \t]*" (lambda () "<br>| "))
       (funcall convert "</table>" (lambda () "<br><br>"))

       ;; Headers (h1-h6)
       (funcall convert "<h\\([1-6]\\)\\(?:[ \t][^>]*\\)?>\\(.*?\\)</h\\1>"
                (lambda ()
                  (let ((level (string-to-number (match-string 1))))
                    (format "<br><br>%s %s<br>"
                            (make-string level ?*)
                            (funcall on-one-line (match-string 2))))))

       ;; Bold, italic, code
       (funcall convert "<\\(?:b\\|strong\\)\\(?:[ \t][^>]*\\)?>\\(.*?\\)</\\(?:b\\|strong\\)>"
                (lambda () (funcall emphasize "*")))
       (funcall convert "<\\(?:i\\|em\\)\\(?:[ \t][^>]*\\)?>\\(.*?\\)</\\(?:i\\|em\\)>"
                (lambda () (funcall emphasize "/")))
       (funcall convert "<code\\(?:[ \t][^>]*\\)?>\\(.*?\\)</code>"
                (lambda () (funcall emphasize "~")))

       ;; Links
       (funcall convert "<a[ \t][^>]*?href=\\([\"']\\)\\(.*?\\)\\1[^>]*>\\(.*?\\)</a>"
                (lambda ()
                  (let ((address (match-string 2))
                        (text (funcall on-one-line (match-string 3))))
                    (if (string-empty-p (replace-regexp-in-string "<[^>]+>" "" text))
                        (format "[[%s]]" address)
                      (format "[[%s][%s]]" address text)))))

       ;; Lists
       (funcall convert "<li\\(?:[ \t][^>]*\\)?>[ \t]*\\(?:<p\\(?:[ \t][^>]*\\)?>\\)?[ \t]*"
                (lambda () "<br>- "))
       (funcall convert "\\(?:</p>\\)?[ \t]*</li>" (lambda () ""))
       (funcall convert "</[uo]l>" (lambda () "<br>"))

       ;; Paragraphs, other blocks, line breaks
       (funcall convert "[ \t]*</p>[ \t]*" (lambda () "\n\n"))
       (funcall convert "[ \t]*\\(?:<br[ \t]*/?>\\|<br[ \t][^>]*>\\|</div>\\|</pre>\\)" (lambda () "\n"))

       ;; Remove remaining HTML tags
       (funcall convert "<[/!?a-z][^>]*>" (lambda () ""))

       ;; Remove spaces at the beginning of lines (those of preformatted text
       ;; are non-breaking spaces at this stage)
       (funcall convert "^[ \t]+" (lambda () ""))

       ;; Decode HTML entities, such as &amp; &eacute; &#8217;
       (funcall convert "&\\(?:#[0-9]+\\|#x[0-9a-f]+\\|[a-z][a-z0-9]*\\);"
                (lambda () (funcall decode-entity (match-string 0))))
       (funcall convert "\u00a0" (lambda () " "))

       ;; Clean up extra whitespace
       (funcall convert "[ \t]+$" (lambda () ""))
       (funcall convert "\n\n\n+" (lambda () "\n\n"))

       (string-trim (buffer-string)))))

 (defun my/org-paste-from-Teams-Word-as-org ()
   "Paste from clipboard and convert to org-mode format.
Content of the clipboard may come from Microsoft Teams, Word, or any HTML source.
On Windows uses CF_HTML via PowerShell; on Linux uses xclip.
Requires my-init--clipboard-html and my/html-to-org."
   (interactive)
   (let ((html (my-init--clipboard-html)))
     (if (string-empty-p (string-trim html))
         (message "No HTML content in clipboard")
       (insert (my/html-to-org html)))))

 (cl-defun my/org-region-to-markdown-clipboard ()
   "Convert Org-mode region to Markdown and copy to clipboard.
With prefix argument NO-TOC, suppress table of contents."
   (interactive)
   ;; before the `let' below: it binds variables defined by the export code
   (require 'ox-md)
   (if (use-region-p)
       (let* ((region-start (region-beginning))
              (region-end (region-end))
              (org-content (buffer-substring-no-properties region-start region-end))
              (no-toc t)
              (markdown-content
               (with-temp-buffer
                 (insert org-content)
                 (org-mode)
                 (let ((org-export-with-toc (not no-toc))
                       (org-export-preserve-breaks t)
                       (org-export-show-temporary-export-buffer nil))
                   (org-md-export-as-markdown))
                 (with-current-buffer "*Org MD Export*"
                   (prog1 (buffer-string)
                     (kill-buffer))))))
         (kill-new markdown-content)
         (message "Region converted to Markdown and copied to clipboard%s"
                  (if no-toc " (no TOC)" "")))
     (message "No region selected")))

 (defun my/markdown-region-to-org-clipboard ()
   "Convert Markdown region to Org-mode and copy to clipboard."
   (interactive)
   (if (use-region-p)
       (progn
         (kill-new (my--markdown-to-org-convert
                    (buffer-substring-no-properties (region-beginning) (region-end))))
         (message "Region converted to Org-mode and copied to clipboard"))
     (message "No region selected")))

 (defun my--markdown-to-org-convert (text)
   "Convert markdown TEXT to org-mode format.
Code, link addresses and escaped characters are first replaced by
placeholders, so that the marks they contain are not converted; they are
put back at the end."
   (require 'org-src) ; for `org-escape-code-in-string'
   (with-temp-buffer
     (insert text)
     (let* ((kept (make-hash-table))
            ;; address, possibly with (parentheses), then optional "title"
            (address "(\\(\\(?:[^()\n]\\|([^()\n]*)\\)+?\\)\\(?:[ \t]+\"[^\"\n]*\"\\)?)")
            (keep (lambda (string)
                    "Store STRING and return its placeholder."
                    (let ((n (hash-table-count kept)))
                      (puthash n string kept)
                      (format "\U0010FF00%d\U0010FF01" n))))
            (convert (lambda (regexp function)
                       "Replace each match of REGEXP by the result of FUNCTION."
                       (goto-char (point-min))
                       (while (re-search-forward regexp nil t)
                         (replace-match (save-match-data (funcall function)) t t)))))

       ;; Code blocks (```lang to #+BEGIN_SRC lang); an unclosed one goes to the end
       (goto-char (point-min))
       (while (re-search-forward
               "^\\([ \t]*\\)\\(```+\\|~~~+\\)[ \t]*\\([^ \t\n`]*\\)[^`\n]*\\(?:\n\\|\\'\\)" nil t)
         (let* ((start (match-beginning 0))
                (indent (match-string 1))
                (fence (match-string 2))
                (lang (match-string 3))
                (code-start (point))
                (closed (re-search-forward
                         (concat "^[ \t]*" (regexp-quote fence) "+[ \t]*$") nil t))
                (code-end (if closed (match-beginning 0) (point-max)))
                (end (if closed (point) (point-max)))
                (code (org-escape-code-in-string
                       (buffer-substring-no-properties code-start code-end))))
           (delete-region start end)
           (goto-char start)
           (insert (funcall keep
                            (concat indent "#+BEGIN_SRC"
                                    (unless (string= lang "") (concat " " lang)) "\n"
                                    code
                                    (unless (or (string= code "") (string-suffix-p "\n" code)) "\n")
                                    indent "#+END_SRC")))))

       ;; Inline code (`code` to ~code~) and escaped characters (\* to *)
       (funcall convert
                "\\\\\\([][\\`*_{}()#+.!|<>~-]\\)\\|\\(`+\\)\\([^`]\\|[^`]\\(?:.\\|\n.\\)*?[^`]\\)\\2"
                (lambda ()
                  (funcall keep
                           (or (match-string 1)
                               (let* ((code (string-trim (match-string 3)))
                                      (mark (if (string-search "~" code) "=" "~")))
                                 (concat mark code mark))))))

       ;; Images with a link ([![alt](image)](url) to [[url][image]])
       (funcall convert (concat "\\[!\\[[^]]*\\]" address "\\]" address)
                (lambda ()
                  (funcall keep (format "[[%s][%s]]" (match-string 2) (match-string 1)))))

       ;; Images (![alt](url) to [[url]])
       (funcall convert (concat "!\\[[^]]*\\]" address)
                (lambda () (funcall keep (format "[[%s]]" (match-string 1)))))

       ;; Links ([text](url) to [[url][text]]); marks in the text are converted below
       (funcall convert (concat "\\[\\([^][]+\\)\\]" address)
                (lambda ()
                  (concat (funcall keep (format "[[%s][" (match-string 2)))
                          (match-string 1)
                          (funcall keep "]]"))))

       ;; Bare addresses
       (funcall convert "https?://[^] \t\n<>\"*`\U0010FF00]*[^] \t\n<>\"*`\U0010FF00_.,;:!?)]"
                (lambda () (funcall keep (match-string 0))))

       ;; Unordered lists (* or + to -), before italic: same star
       (funcall convert "^\\([ \t]*\\)[*+] " (lambda () (concat (match-string 1) "- ")))

       ;; Bold and italic, longest marks first. As in Org, a mark inside a word
       ;; (my_big_file) or next to a space (2 * 3) is an ordinary character.
       (dolist (marks '(("***" "*/" "/*") ("___" "*/" "/*")
                        ("**" "*" "*") ("__" "*" "*")
                        ("*" "/" "/") ("_" "/" "/")))
         (let* ((mark (regexp-quote (nth 0 marks)))
                (char (substring (nth 0 marks) 0 1))
                (edge (concat "[^ \t\n" char "]")))
           (goto-char (point-min))
           (while (re-search-forward
                   (concat "\\(?:^\\|[^[:alnum:]" char "]\\)\\(" mark "\\)"
                           "\\(" edge "\\|" edge "\\(?:.\\|\n[ \t]*[^ \t\n]\\)*?" edge "\\)"
                           "\\(" mark "\\)\\(?:$\\|[^[:alnum:]" char "]\\)")
                   nil t)
             (let ((end (copy-marker (match-end 3))))
               (replace-match (funcall keep (nth 2 marks)) t t nil 3)
               (replace-match (funcall keep (nth 1 marks)) t t nil 1)
               (goto-char end)
               (set-marker end nil)))))

       ;; Headers (# to *), last: their stars would be taken for bold, italic or list marks
       (funcall convert "^\\(#+\\) "
                (lambda () (concat (make-string (length (match-string 1)) ?*) " ")))

       ;; Put back what was kept; it may itself contain placeholders
       (goto-char (point-min))
       (while (re-search-forward "\U0010FF00\\([0-9]+\\)\U0010FF01" nil t)
         (let ((start (match-beginning 0)))
           (replace-match (gethash (string-to-number (match-string 1)) kept "") t t)
           (goto-char start))))

     (buffer-string)))

 (ert-deftest my--markdown-to-org-convert ()
   :tags '(init)
   (dolist (case '(("## T\n**b** *i* `c`" . "** T\n*b* /i/ ~c~")
                   ("* one *i*\n  + two" . "- one /i/\n  - two")
                   ("my_big_file, 2 * 3 * 4, _a_b_" . "my_big_file, 2 * 3 * 4, /a_b/")
                   ("***x*** **a *b* c**" . "*/x/* *a /b/ c*")
                   ("`a_b_c *x*` \\*y\\*" . "~a_b_c *x*~ *y*")
                   ("```sh\n# a_b_c\n* d\n```" . "#+BEGIN_SRC sh\n# a_b_c\n,* d\n#+END_SRC")
                   ("![alt](a_b_c.png) [**x**](u_v_w)" . "[[a_b_c.png]] [[u_v_w][*x*]]")
                   ("see http://h/a_b_c" . "see http://h/a_b_c")))
     (should (string= (cdr case) (my--markdown-to-org-convert (car case))))))

 (defun my/paste-markdown-as-org ()
   "Paste clipboard content, converting from markdown to org-mode format."
   (interactive)
   (let* ((markdown-text (current-kill 0))
          (org-text (my--markdown-to-org-convert markdown-text)))
     (insert org-text)))


 ) ; end of init section

(my-init--with-duration-measured-section 
 t
 "org-mode H (miscellaneous and hydra)"

;;; avoid electric indentation:
 (when (fboundp 'electric-indent-mode) (electric-indent-mode -1))

 (use-package olivetti
   :defer t
   :config (my-init--message-package-loaded "olivetti"))

 (defun my-org-occur ()
   (interactive)
   (occur ";;;\\s-===\\|^;;;\\s-===")
   ;; if "^" at the beginning: beginning of line
   )

 (defun my/switch-between-language-org-files ()
   "When in code buffer, switch between 'en' and 'fr' files. Useful when working on website."
   (interactive)
   (let* ((buffer-file-name1 (buffer-file-name)) ; c:/.../abc.org
          (target
           (cond ((string-match "/en/" buffer-file-name1)
                  (replace-regexp-in-string "/en/" "/fr/" buffer-file-name1))
                 ((string-match "/fr/" buffer-file-name1)
                  (replace-regexp-in-string "/fr/" "/en/" buffer-file-name1))
                 (t (error "Neither '/en/' or '/fr/' found in file path: %s" buffer-file-name1)))))
     (find-file target)))

 (defun my-org-fontify-dollar-words ()
   "Fontify words beginning with $ followed by letters as verbatim in org-mode."
   (font-lock-add-keywords
    nil
    '(("\\$[a-zA-Z]+" 0 'org-verbatim prepend))
    ;; org-code to be displayed as code
    ))

 (add-hook 'org-mode-hook 'my-org-fontify-dollar-words)

 ;; Rainbow "ultrathink", as in Claude Code:
 (defconst *my-org-ultrathink-colors*
   '(("u" "#eb5f57" "#b64633")
     ("l" "#f58b57" "#b0522a")
     ("t" "#fac35f" "#a65d18")
     ("r" "#91c882" "#946609")
     ("a" "#82aadc" "#677a18")
     ("t" "#9b82c8" "#0b8636")
     ("h" "#c882b4" "#1f789b")
     ("i" "#eb5f57" "#4a6bb8")
     ("n" "#f58b57" "#675eb5")
     ("k" "#fac35f" "#9e568c"))
   "Letters of `ultrathink', each with its color on dark and on light background.")

 (defun my-org--ultrathink-face (index)
   "Return the name of the face of the letter number INDEX (from 1) of `ultrathink'."
   (intern (format "my-org-ultrathink-%d" index)))

 ;; One face per letter, so that colors follow a change of theme:
 (cl-loop for (letter dark light) in *my-org-ultrathink-colors*
          for index from 1
          do (custom-declare-face
              (my-org--ultrathink-face index)
              `((((background dark)) :foreground ,dark)
                (t :foreground ,light))
              (format "Face for letter %d (%s) of `ultrathink' in org-mode." index letter)
              :group 'org-faces))

 (defun my-org--match-ultrathink (limit)
   "Search for the word `ultrathink' up to LIMIT, whatever its case.
Each letter is a group of the match."
   (let ((case-fold-search t))
     (re-search-forward
      (concat "\\<"
              (mapconcat (lambda (entry) (format "\\(%s\\)" (car entry)))
                         *my-org-ultrathink-colors* "")
              "\\>")
      limit t)))

 (defun my-org-fontify-ultrathink ()
   "Display the word `ultrathink' in rainbow colors in org-mode."
   (font-lock-add-keywords
    nil
    (list (cons #'my-org--match-ultrathink
                (cl-loop for index from 1 to (length *my-org-ultrathink-colors*)
                         collect `(,index ',(my-org--ultrathink-face index) prepend))))
    'append)) ; after org's own keywords, to be visible in headlines, bold, etc.

 (add-hook 'org-mode-hook 'my-org-fontify-ultrathink)

 (defhydra hydra-org-mode (:exit t :hint nil)
   "
^Org-mode hydra:
^---------------
[h]: occur in headlines (based on org-occur)
[o]: occur in all document || M-x occur (M-s o) || [c] : my occur
Navigate in text: C-UP or C-DOWN to move by paragraphs | M-h to select paragraph
                  Alt-V to scroll up | C-v to scroll down
                  C-c C-SPC ace jump | C-l to center screen
                  C-SPC to mark | C-u C-SPC to go to previous mark
         in tree: C-c C-n or C-c C-p to move by heading | C-c C-b or C-c C-f same level
                  C-c C-u to move to parent heading
         search in headings : C-s [swiper] * foo | C-M-s > ^*.* foo > C-s or C-r
Blocks: copy src [b]lock || C-(cvu) to go to block header || TAB sur BEGIN ou END || (org-show-all) (org-hide-block-all)
                   #+STARTUP: hideblocks #+STARTUP: nohideblocks
Embedded: C-c C-x C-v = org-toggle-inline-images ; #+ STARTUP: inlineimages
          LaTeX : C-c C-x C-l ; #+ STARTUP: latexpreview
Tree: TAB and Shift-TAB to develop or reduce the current or whole tree
      M-(SHIFT-)LEFT to modify the current level (so Ctrl to move)
      M-UP to move a block
      [n], [w]: narrow (C-x n s or M-x org-narrow-to-subtree) then widen (C-x n w or M-x widen)
      C-c / r : sparse-tree
Links: C-c C-l to create or edit [ [file:abc][name] ], [ [myimage.png] ]
       C-c C-o to follow
       image in clipboard, saved as a file and linked here: M-x my/paste-image-from-clipboard-as-link
Abbrev: C-_, C-q SPACE, M-x unexpand-abbrev
Table: C-c } to see raw/col # | C-c C-c to update (in TBLFM) |  org-table-export pour exporter une table en CSV | M-S-RIGHT to insert column
Appearance : [v] olivetti-mode
[e] : import/export | [p] : view in browser like GitHub, with links (mdview)
Agenda: [1] personal todo file (or S-F10) | C-c a a || C-c a 1 pour custom ; et C-c a t pour tasks
LaTeX fragments: C-c C-x C-l (org-toggle-latex-fragment)
Web site: [s]witch between FR and EN org files"
   ("b" #'my/copy-block)
   ("c" #'my-org-occur)
   ("e" #'hydra-org-export/body)
   ;; ("d" #'my/ispell-show-personal-directories)
   ("h" #'my/org-occur-and-hide-content)
   ("n" #'org-narrow-to-subtree)
   ("o" #'org-occur)
   ("p" #'my/markdown-preview-in-browser)
   ("s" #'my/switch-between-language-org-files)
   ("v" #'olivetti-mode)
   ("w" #'widen)
   ("1" #'my/org-agenda-switch-to-perso-file)
   ("<kp-1>" #'my/org-agenda-switch-to-perso-file)) ; end of hydra

 (defhydra hydra-org-export (:exit t :hint nil)
   "
^Org-mode import/export hydra:
^-----------------------------

Copy from org to clipboard, under following format:
   [1] Word / Teams / Thunderbird / Gmail (Windows: CF_HTML, Linux: xclip)
   [2] markdown

Paste into org-mode from clipboard under following format:
   [3] from Word / Teams / HTML into org (Windows: CF_HTML, Linux: xclip)
   [4] from markdown into org
   [5] raw HTML, with visible tags (M-x my/paste-clipboard-as-raw-html)
"
   ("1" #'my/org-copy-region-ready-to-be-pasted-into-Word-Teams-Thunderbird-Gmail)
   ("2" #'my/org-region-to-markdown-clipboard)
   ("3" #'my/org-paste-from-Teams-Word-as-org)
   ("4" #'my/paste-markdown-as-org)
   ("5" #'my/paste-clipboard-as-raw-html)
   ) ; end of hydra
 
 ) ; end of init section



;;; end of init--org.el
