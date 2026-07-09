#lang racket

(require racket/runtime-path
         "diagnostics.rkt"
         "reader.rkt")

(provide default-schema
         default-schema-file
         load-schema
         load-schema/report)

(define-runtime-path default-schema-file "../examples/standard/schema/default.rktd")

(define allowed-rule-keys '(required type enum min max deprecated merge))
(define allowed-types '(string integer symbol))
(define allowed-merge-policies '(replace forbid))

(define (schema-diagnostic code message source actual expected suggestion)
  (make-diagnostic 'error 'schema code message
                   #:path source
                   #:actual actual
                   #:expected expected
                   #:suggestion suggestion))

(define (field-path->string value)
  (cond
    [(symbol? value) (symbol->string value)]
    [(string? value) value]
    [else #f]))

(define (valid-rule-value? key value)
  (case key
    [(required deprecated) (boolean? value)]
    [(type) (member value allowed-types)]
    [(enum) (and (list? value) (andmap symbol? value))]
    [(min max) (integer? value)]
    [(merge) (member value allowed-merge-policies)]
    [else #f]))

(define (parse-rule-option option source)
  (cond
    [(and (list? option) (= (length option) 2) (symbol? (car option)))
     (define key (car option))
     (define value (cadr option))
     (cond
       [(not (member key allowed-rule-keys))
        (values #f
                (list (schema-diagnostic 'unknown-rule
                                         "schema field option is not recognized"
                                         source
                                         key
                                         allowed-rule-keys
                                         "remove the option or teach the schema loader about it")))]
       [(not (valid-rule-value? key value))
        (values #f
                (list (schema-diagnostic 'invalid-rule-value
                                         "schema field option has an invalid value"
                                         source
                                         option
                                         (format "valid value for ~a" key)
                                         "fix the rule value in the schema file")))]
       [else (values (cons key value) '())])]
    [else
     (values #f
             (list (schema-diagnostic 'malformed-rule
                                      "schema field option must look like (key value)"
                                      source
                                      option
                                      "(required #t), (type string), (min 1), etc."
                                      "rewrite the option as a two-element list")))]))

(define (parse-field form source)
  (cond
    [(and (list? form) (>= (length form) 2) (eq? (car form) 'field))
     (define path (field-path->string (cadr form)))
     (define options (cddr form))
     (cond
       [(not path)
        (values #f '()
                (list (schema-diagnostic 'invalid-field-path
                                         "schema field path must be a symbol or string"
                                         source
                                         (cadr form)
                                         "field path"
                                         "use a dotted symbol such as simulation.timeout")))]
       [else
        (define-values (rules diags)
          (for/fold ([rules '()] [diags '()]) ([option (in-list options)])
            (define-values (rule option-diags) (parse-rule-option option source))
            (values (if rule (cons rule rules) rules)
                    (append diags option-diags))))
        (values path (make-immutable-hash (reverse rules)) diags)])]
    [else
     (values #f '()
             (list (schema-diagnostic 'malformed-field
                                      "schema entry must look like (field path options ...)"
                                      source
                                      form
                                      "(field model.version (required #t) (type string))"
                                      "rewrite the schema entry as a field declaration")))]))

(define (parse-schema-datum datum source)
  (cond
    [(and (list? datum) (pair? datum) (eq? (car datum) 'schema))
     (for/fold ([entries '()] [diags '()]) ([field-form (in-list (cdr datum))])
       (define-values (path rule field-diags) (parse-field field-form source))
       (values (if path (cons (cons path rule) entries) entries)
               (append diags field-diags)))]
    [else
     (values '()
             (list (schema-diagnostic 'malformed-schema
                                      "top-level schema datum must start with schema"
                                      source
                                      datum
                                      "(schema (field ...))"
                                      "wrap field declarations in a schema form")))]))

(define (load-schema/report path)
  (define source (path->string path))
  (define-values (datums read-diags) (read-datum-stream path))
  (define-values (entries parse-diags)
    (for/fold ([entries '()] [diags '()]) ([datum (in-list datums)])
      (define-values (datum-entries datum-diags) (parse-schema-datum datum source))
      (values (append entries datum-entries)
              (append diags datum-diags))))
  (values (make-immutable-hash entries)
          (append read-diags parse-diags)))

(define (load-schema path)
  (define-values (schema _diags) (load-schema/report path))
  schema)

(define default-schema
  (load-schema default-schema-file))