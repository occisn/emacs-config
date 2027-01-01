;;; -*- lexical-binding: t; byte-compile-warnings: (not docstrings docstrings-wide) -*-

;;; ===
;;; ===========================
;;; ===== MAXIMA LANGUAGE =====
;;; ===========================

(my-init--with-duration-measured-section 
 t
 "Maxima language"

 (when *my-init--windows-p*
   (if (my-init--directory-exists-p *maxima-directory*)
       (my-init--add-to-path-and-exec-path "Maxima" *maxima-directory*)
     (my-init--warning "!! *maxima-directory* is nil or does not exist: %s" *maxima-directory*)))

 ;; reference: https://orgmode.org/worg/org-contrib/babel/languages/ob-doc-maxima.html

 ;; Babel: see `*my-init--org-babel-languages*' in init--org.el

 ) ; end of init section



;;; end of init--lang-maxima.el
