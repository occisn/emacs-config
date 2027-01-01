;;; -*- lexical-binding: t; byte-compile-warnings: (not docstrings docstrings-wide) -*-

;;; ===
;;; ======================
;;; ===== HTML / CSS =====
;;; ======================

(my-init--with-duration-measured-section
 t
 "HTML / CSS"

 ;; https://www.html.am/reference/html-special-characters.cfm

 ;; === Display line number

 (dolist (mode '(mhtml-mode-hook css-mode-hook))
   (add-hook mode (lambda () (display-line-numbers-mode 1))))

 ) ; end of init section
