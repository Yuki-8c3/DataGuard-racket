#lang racket

(require "diagnostics.rkt")

(provide (struct-out ast-node)
         parse-stream
         parse-stream/report)

(struct ast-node (kind name value children location source) #:transparent)

(define (parse-value value)
  (cond
    [(list? value) value]
    [else value]))

(define (source->string source)
  (if (path? source) (path->string source) (format "~a" source)))

(define (parse-diagnostic code message path location actual expected suggestion)
  (make-diagnostic 'error 'parse code message
                   #:location location
                   #:path (source->string path)
                   #:actual actual
                   #:expected expected
                   #:suggestion suggestion))

(define (parse-form/report form path location)
  (define diags '())
  (define (with-diag code message actual expected suggestion)
    (set! diags
          (cons (parse-diagnostic code message path location actual expected suggestion)
                diags)))
  (define node
    (cond
      [(and (list? form) (pair? form) (symbol? (car form)))
       (define head (car form))
       (define rest (cdr form))
       (cond
         [(member head '(extends include reference))
          (unless (= (length rest) 1)
            (with-diag 'malformed-directive
                       "configuration directive must contain exactly one target"
                       form
                       (format "(~a \"path.rktd\")" head)
                       "provide one relative or absolute config path"))
          (ast-node 'directive head (and (= (length rest) 1) (parse-value (car rest))) '() location path)]
         [(and (= 2 (length form))
               (not (list? (cadr form)))
               (not (pair? (cadr form))))
          (ast-node 'field head (parse-value (cadr form)) '() location path)]
         [else
          (define child-results
            (for/list ([child (in-list rest)])
              (call-with-values (lambda () (parse-form/report child path location)) cons)))
          (define children (map car child-results))
          (set! diags (append (apply append (map cdr child-results)) diags))
          (ast-node 'section head '() children location path)])]
      [else
       (with-diag 'invalid-form
                  "configuration form must be a list whose first element is a symbol"
                  form
                  "section, field, or directive form"
                  "write forms such as (simulation (timeout 3600))")
       (ast-node 'scalar 'scalar (parse-value form) '() location path)]))
  (values node (reverse diags)))

(define (parse-stream/report datums path)
  (define results
    (for/list ([datum (in-list datums)] [index (in-naturals 1)])
      (call-with-values (lambda () (parse-form/report datum path index)) cons)))
  (values (map car results)
          (apply append (map cdr results))))

(define (parse-stream datums path)
  (define-values (nodes _diags) (parse-stream/report datums path))
  nodes)