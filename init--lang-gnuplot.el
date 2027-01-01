;;; -*- lexical-binding: t; byte-compile-warnings: (not docstrings docstrings-wide) -*-

;;; ===
;;; ===================
;;; ===== GNUPLOT =====
;;; ===================

(my-init--with-duration-measured-section 
 t
 "Gnuplot"

 (add-hook 'gnuplot-mode-hook (lambda () (display-line-numbers-mode 1)))

 (if *my-init--windows-p*
     (progn
       (unless (my-init--directory-exists-p *gnuplot-directory*)
         (my-init--warning "!! *gnuplot-directory* is nil or does not exist: %s" *gnuplot-directory*))
       (unless (my-init--file-exists-p *gnuplot-program*)
         (my-init--warning "!! *gnuplot-program* is nil or does not exist: %s" *gnuplot-program*)))
   ;; Linux: gnuplot expected in PATH
   (unless (executable-find "gnuplot")
     (my-init--warning "!! gnuplot not found in PATH")))

 ;; Windows: show curves in a window of gnuplot, not inside Emacs. The package
 ;; inserts images when it sees the prompt `gnuplot>', which gnuplot does not
 ;; print on Windows when started by Emacs: no curve would be shown.
 ;; GNUTERM is the terminal used by gnuplot if the script sets none.
 (defvar gnuplot-inline-image-mode)     ; to avoid compilation warning
 (when *my-init--windows-p*
   (setq gnuplot-inline-image-mode nil)
   (unless (getenv "GNUTERM")
     (setenv "GNUTERM" "windows")))

 (use-package gnuplot-mode
   :mode ("\\.[Gg][Pp]\\'" . gnuplot-mode)
   :init
   (setq gnuplot-program *gnuplot-program*)
   (when (my-init--directory-exists-p *gnuplot-directory*)
     (my-init--add-to-path-and-exec-path "Gnuplot" *gnuplot-directory*))
   :config
   (my-init--message-package-loaded "gnuplot-mode")
   ;; (setq auto-mode-alist 
   ;;   (append '(("\\.\\(gp\\|gnuplot\\)$" . gnuplot-mode)) auto-mode-alist))
   )

 ;; Babel: see `*my-init--org-babel-languages*' in init--org.el

 ;; ... and Gnuplot package shall be installed
 ;; inspiration: https://emacs.stackexchange.com/questions/59517/org-plot-with-gnuplot-searching-for-program-no-such-file-or-direcotry-aspell 

 (defhydra hydra-gnuplot (:exit t :hint nil)
   "
^Gnuplot hydra:
^--------------

C-c C-b to send the whole buffer to gnuplot
C-c C-r to send the region
C-c C-l to send the current line
C-c C-e to show the gnuplot buffer, with its error messages

(end)"
   ;; ("e" #'a-function)
   )
 
 ) ; end of init section



;;; end of init--lang-gnuplot.el
