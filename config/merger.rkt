#lang racket

(require "resolver.rkt"
         "diagnostics.rkt")

(provide merge-layers
         merge-layers/report
         merge-layers/checked
         override-trace->string
         layer-kind-priority
         (struct-out config-value)
         (struct-out override-trace))

(struct config-value (value source) #:transparent)
(struct override-trace (path from to) #:transparent)

(define (value->string value)
  (format "~s" value))

(define (source->string source)
  (format "~a" source))

(define (override-trace->string trace)
  (define path (override-trace-path trace))
  (define from (override-trace-from trace))
  (define to (override-trace-to trace))
  (cond
    [(not from)
     (format "~a set to ~a from ~a"
             path
             (value->string (config-value-value to))
             (source->string (config-value-source to)))]
    [else
     (format "~a changed from ~a in ~a to ~a in ~a"
             path
             (value->string (config-value-value from))
             (source->string (config-value-source from))
             (value->string (config-value-value to))
             (source->string (config-value-source to)))]))

(define (join-path prefix key)
  (if prefix
      (string->symbol (format "~a.~a" prefix key))
      key))

(define (layer-kind-priority kind)
  (case kind
    [(reference) 0]
    [(extends) 1]
    [(include) 2]
    [(current) 3]
    [else 2]))

(define (ordered-layers layers)
  (sort layers < #:key (lambda (layer) (layer-kind-priority (config-layer-kind layer)))))

(define (merge-policy schema key)
  (define rule (and schema (hash-ref schema (symbol->string key) #f)))
  (if rule (hash-ref rule 'merge 'replace) 'replace))

(define (merge-forbidden-diagnostic key previous current)
  (make-diagnostic 'error 'merge 'merge-forbidden
                   (format "field ~a cannot be overridden by merge policy" key)
                   #:path (symbol->string key)
                   #:actual (config-value-value current)
                   #:expected (config-value-value previous)
                   #:source (config-value-source current)
                   #:suggestion "remove the override or change the field merge policy"))

(define (flatten-hash entries prefix source acc trace-list diag-list schema)
  (for/fold ([result acc] [traces trace-list] [diags diag-list]) ([(k v) (in-hash entries)])
    (define next-key (join-path prefix k))
    (if (hash? v)
        (flatten-hash v next-key source result traces diags schema)
        (let* ([previous (hash-ref result next-key #f)]
               [current (config-value v source)]
               [policy (merge-policy schema next-key)])
          (cond
            [(and previous (eq? policy 'forbid) (not (equal? (config-value-value previous) v)))
             (values result traces (cons (merge-forbidden-diagnostic next-key previous current) diags))]
            [else
             (define updated (hash-set result next-key current))
             (define trace (override-trace next-key previous current))
             (values updated (cons trace traces) diags)])))))

(define (merge-layers/checked layers [schema #f])
  (define-values (merged traces diags)
    (for/fold ([result (hash)] [trace-list '()] [diag-list '()]) ([layer (in-list (ordered-layers layers))])
      (define source (path->string (config-layer-path layer)))
      (define entries (config-layer-entries layer))
      (flatten-hash entries #f source result trace-list diag-list schema)))
  (values merged (reverse traces) (reverse diags)))

(define (merge-layers/report layers)
  (define-values (merged traces _diags) (merge-layers/checked layers))
  (values merged traces))

(define (merge-layers layers)
  (define-values (merged _traces _diags) (merge-layers/checked layers))
  merged)