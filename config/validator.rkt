#lang racket

(require "diagnostics.rkt"
         "merger.rkt"
         "schema.rkt")

(provide validate-config)

(define (lookup merged key)
  (hash-ref merged key #f))

(define (value-has-type? value expected)
  (case expected
    [(string) (string? value)]
    [(integer) (integer? value)]
    [(symbol) (symbol? value)]
    [else #t]))

(define (validate-known-field! path rule value-entry diags)
  (define updated diags)
  (cond
    [(not value-entry)
     (when (hash-ref rule 'required #f)
       (set! updated
             (cons (make-diagnostic 'error 'validate 'missing-field
                                    (format "required field ~a is missing" path)
                                    #:path path
                                    #:expected "present"
                                    #:suggestion (format "add (~a ...) to the effective configuration" path))
                   updated)))]
    [else
     (define value (config-value-value value-entry))
     (define source (config-value-source value-entry))
     (when (hash-has-key? rule 'type)
       (define expected (hash-ref rule 'type))
       (unless (value-has-type? value expected)
         (set! updated
               (cons (make-diagnostic 'error 'validate 'invalid-type
                                      (format "field ~a has an invalid type" path)
                                      #:path path
                                      #:actual value
                                      #:expected expected
                                      #:source source
                                      #:suggestion "change the value to the expected datum type")
                     updated))))
     (when (hash-has-key? rule 'enum)
       (unless (member value (hash-ref rule 'enum))
         (set! updated
               (cons (make-diagnostic 'error 'validate 'invalid-enum
                                      (format "field ~a is not one of the allowed values" path)
                                      #:path path
                                      #:actual value
                                      #:expected (hash-ref rule 'enum)
                                      #:source source
                                      #:suggestion "choose one of the allowed symbolic values")
                     updated))))
     (when (hash-has-key? rule 'min)
       (when (and (integer? value) (< value (hash-ref rule 'min)))
         (set! updated
               (cons (make-diagnostic 'error 'validate 'out-of-range
                                      (format "field ~a is below minimum" path)
                                      #:path path
                                      #:actual value
                                      #:expected (hash-ref rule 'min)
                                      #:source source
                                      #:suggestion "increase the value to the allowed range")
                     updated))))
     (when (hash-has-key? rule 'max)
       (when (and (integer? value) (> value (hash-ref rule 'max)))
         (set! updated
               (cons (make-diagnostic 'error 'validate 'out-of-range
                                      (format "field ~a exceeds maximum" path)
                                      #:path path
                                      #:actual value
                                      #:expected (hash-ref rule 'max)
                                      #:source source
                                      #:suggestion "decrease the value to the allowed range")
                     updated))))])
  updated)

(define (validate-unknown-fields merged schema diags)
  (for/fold ([updated diags]) ([(key value-entry) (in-hash merged)])
    (define path (symbol->string key))
    (if (hash-has-key? schema path)
        updated
        (cons (make-diagnostic 'error 'validate 'unknown-field
                               (format "field ~a is not defined by the schema" path)
                               #:path path
                               #:actual (config-value-value value-entry)
                               #:expected "known schema field"
                               #:source (config-value-source value-entry)
                               #:suggestion "check spelling or add the field to the standard schema")
              updated))))

(define (validate-config merged [schema default-schema])
  (define diags '())
  (for ([(path rule) (in-hash schema)])
    (define key (string->symbol path))
    (set! diags (validate-known-field! path rule (lookup merged key) diags)))
  (reverse (validate-unknown-fields merged schema diags)))