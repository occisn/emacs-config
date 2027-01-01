;;; -*- lexical-binding: t; byte-compile-warnings: (not docstrings docstrings-wide) -*-

;;; =====================
;;; === C++, CPP, Cpp ===
;;; =====================

(my-init--with-duration-measured-section 
 t
 "C++ programming language"

 ;; === gcc in path
 
 (if *my-init--windows-p*
     ;; Windows: add g++ to PATH
     (if (my-init--directory-exists-p *gpp-path*)
         (my-init--add-to-path-and-exec-path "gpp" *gpp-path*)
       (my-init--warning "!! *gpp-path* is nil or does not exist: %s" *gpp-path*))
   ;; Linux: g++ expected in PATH
   (unless (executable-find "g++")
     (my-init--warning "!! g++ not found in PATH")))

 ;; === Display line number
 
 (dolist (mode '(c++-mode-hook c++-ts-mode-hook))
   (add-hook mode (lambda () (display-line-numbers-mode 1))))

 ;; === Babel

 ;; (C . t) is enough for C and C++
 
 ;; === switch/toggle among source, header and test files

 ;; see init--lang-c.el

 ;; === jump to main

 ;; function 'my/jump-to-c-main' defined above

 ;; === add hpp header guard

 ;; function 'my/insert-cpp-header-guard' defined above

 ;; === stand-alone & compile

 ;; function 'my/create-shell-window' defined above

 (defconst *my-init--gpp-flags* "-Wall -Wextra -std=c++17 -O3"
   "Flags used to compile a single C++ file.")

 (defun my/cpp-save-compile-and-run-cpp-file ()
   "Compile and execute the current C++ file using g++."
   (interactive)
   (my-init--c-compile-and-run-current-file "g++" *my-init--gpp-flags*))

 ;; === stand-alone & shell

 (defun my/compile-and-execute-current-cpp-buffer-in-eshell ()
   "Save and compile current C++ file in eshell"
   (interactive)
   (my-init--c-compile-and-run-current-file-in-eshell "g++" *my-init--gpp-flags*))

 ;; === project & compile, projectile and commands

 ;; functions defined above (C)

 ;; === keys

 ;; function 'my-init--c-set-keys' defined above (C)

 (dolist (hook '(c++-mode-hook c++-ts-mode-hook))
   (add-hook hook #'my-init--c-set-keys))

 ;; === my/dired-clean-build-artifacts

 ;; defined above
 
 ;; === Abbrev for C++

 ;; 'my-init--c-define-abbrevs' is defined above

 (dolist (hook '(c++-mode-hook c++-ts-mode-hook))
   (add-hook hook (lambda ()
                    (my-init--c-define-abbrevs *my-init--c-common-abbrevs*))))

 ;; === Occur

 ;; Function 'my-c-occur' is defined above.
 
 ;; === clangd

 ;; path to clangd: see init--lang-c.el

 ;; === treesitter installation

 ;; (treesit-library-abi-version) --> 14 ; expects version 14

 (add-to-list 'treesit-language-source-alist
              '(cpp "https://github.com/tree-sitter/tree-sitter-cpp"))

 ;; M-x treesit-install-language-grammar RET c RET
 ;; and c++
 ;; to compile and install
 
 (let ((ts-lib (or *cpp-tree-sitter-dll*
                   (and *my-init--linux-p*
                        (let ((so (expand-file-name "tree-sitter/libtree-sitter-cpp.so" user-emacs-directory)))
                          (when (file-exists-p so) so))))))
   (if (my-init--file-exists-p ts-lib)
       ;; Remap c++-mode to c++-ts-mode (Tree-sitter version):
       (add-to-list 'major-mode-remap-alist '(c++-mode . c++-ts-mode))
     (my-init--warning "!! cpp tree-sitter dll not found: %s" ts-lib)))
 
 ;; === lsp (alternative to eglot)

 ;; void
 
 ;; === Eglot (alternative to lsp)

 (let ((gpp-found (or (my-init--file-exists-p *gpp-exe*)
                      (and *my-init--linux-p* *gpp-exe* (executable-find *gpp-exe*)))))
   (if gpp-found
       (with-eval-after-load 'eglot
         (add-to-list
          'eglot-server-programs
          ;; C++ only: C has its own entry, with other options, in init--lang-c.el
          `((c++-mode c++-ts-mode)
            "clangd"
            ,(concat "--query-driver=" *gpp-exe*))))
     (my-init--warning "!! g++ not found: %s" *gpp-exe*)))

 ;; use-package eglot, which also starts eglot for C++
 ;; see C above
 
 ;; use-package company
 ;; see C above
 
 ;; === Indentation
 
 (add-hook 'c++-mode-hook
           (lambda ()
             (c-set-style "stroustrup")
             (setq c-basic-offset 4)))

 ;; already stated elsewhere in this file:
 ;; (setq-default indent-tabs-mode nil)

 ;; normally default:
 ;; (global-font-lock-mode t)

 ;; function my/indent-eglot-buffer defined above

 ;; === hideshow

 (add-hook 'c++-ts-mode-hook 'hs-minor-mode)
 (add-hook 'c++-mode-hook 'hs-minor-mode)

 ;; settings and keys: see init--lang-c.el

 ;; === alternative: ts-fold (not available with use-package)

 ;; void
 
 ;; === expand-region

 ;; expand-region package already loaded in lisp section

 ;; === imenu list in side bar

 ;; imenu-list package already loaded in lisp section
 
 ;; === snippets: see abbrev above (no yasnippet)

 ;; === C++ hydra
 
 (defhydra hydra-cpp (:exit t :hint nil)
   "
^C++ hydra:
^----------
FILES: [h]: switch between source and header files | [t]: switch between source and test files
       C-c m jump to main | C-c h insert h/hpp header guard
MOVEMENT:
   move among top-level expressions + select: C-M-a, C-M-e C-M-h
   forward/backward expression: C-M-f, C-M-b
   next/previous sibling C-M-n, C-M-p
   up/down in tree C-M-u C-M-d
JUMP TO TOP-LEVEL EXP: [c] : occur | M-x imenu (M-g i)
SELECT: select sexp: C-= (expand-region)
MANIPULATE EXP: [...]
COLLAPSE: hideshow : C-c f h / s / t : hide / show / toggle current block
                     C-c f H / S     : hide / show all
MACROS: [...]
INDENT: [i]ndent (eglot-format-buffer)
COMMENT: M-; for end of line or selection | C-x C-; for line | M-x comment-region | M-x uncomment-region
DOCUMENTATION: bottom of screen (automatic) and more with [d] (M-x eldoc-doc-buffer) or C-h .
REFERENCES: M-. M-, : goto function/variable definition, and back (xref-find-definitions via eglot)
            M-? : find all references (xref-find-references via eglot)
ABBREV: [...]
COMPLETE: C-M-i   completion (eglot)
REFACTOR: [r]efactor symbol at point (eglot-rename) | [projectile]
EXECUTE:
   ONE FILE with compile: my/cpp-save-compile-and-run-cpp-file = save, compile and run (g++ ...)
   ONE FILE with shell: [s] : show eshell
                        [x] : compile & execute in shell (g++ ...)
   PROJECT with M-x compile: C-c C-c, compile project
                             my/compile-and-run-makefile-project = save compile and run (M-x compile > make && make run)
                             (M-x compile > make test) or my/test-makefile-project
   PROJECT with projectile: C-c C-l to clean (C-c p c c > make clean)
                            C-c C-m to make (C-c p c c > make)
                            C-c C-r to run (C-c p c c > make run) (or C-c p c r)
                            C-c C-t to test (C-c p c c > make test)
DEBUG: C-c a to implement eglot proposed action / correction (eglot-code-actions) | C-h . to access to overlaid eglot/clangd warning
CLEAN: my/dired-clean-build-artifacts (before resynchronization of Dropbox)
SPECIFIC: M-x eglot-shutdown | M-x eglot-reconnect
"
   ("c" #'my-c-occur)
   ("d" #'eldoc-doc-buffer)
   ("h" #'my/toggle-c-h)
   ("i" #'my/indent-eglot-buffer)
   ("r" #'eglot-rename)
   ("s" #'my/create-shell-window)
   ("t" #'my/toggle-source-test)
   ("x" #'my/compile-and-execute-current-cpp-buffer-in-eshell)
   
   ) ; end of hydra
 ) ; end of init section


;;; end of init--lang-cpp.el
