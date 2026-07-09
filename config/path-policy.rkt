#lang racket

(provide resolve-config-path
         ensure-safe-root)

(define (ensure-safe-root root)
  (define resolved (simplify-path (expand-user-path root)))
  (if (directory-exists? resolved)
      resolved
      (current-directory)))

(define (canonical-path-string path)
  (string-replace (path->string (simplify-path (expand-user-path path))) "\\" "/"))

(define (path-under-root? path root)
  (define p-str (canonical-path-string path))
  (define r-str (canonical-path-string root))
  (define r-prefix (if (string-suffix? r-str "/") r-str (string-append r-str "/")))
  (or (string=? p-str r-str)
      (string-prefix? p-str r-prefix)))

(define (resolve-config-path raw-path [root (current-directory)])
  (unless raw-path
    (raise-user-error 'resolve-config-path "configuration path is required"))
  (define base (ensure-safe-root root))
  (define candidate
    (if (absolute-path? raw-path)
        (string->path raw-path)
        (build-path base (if (path? raw-path) raw-path (string->path raw-path)))))
  (define resolved (simplify-path candidate))
  (unless (file-exists? resolved)
    (raise-user-error 'resolve-config-path "configuration file not found: ~a" resolved))
  (unless (path-under-root? resolved base)
    (raise-user-error 'resolve-config-path "configuration path escapes the allowed root: ~a" resolved))
  resolved)