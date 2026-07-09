#lang racket

(require "merger.rkt"
         "diagnostics.rkt")

(provide analyze-config)

(define (config-ref-value merged path)
  (define entry (hash-ref merged path #f))
  (and entry (config-value-value entry)))

(define (analyze-config merged)
  (define diags '())
  (define timeout (config-ref-value merged 'simulation.timeout))
  (define retry (config-ref-value merged 'simulation.retry))
  (when (and (integer? timeout) (> timeout 7200))
    (set! diags (cons (make-diagnostic 'warning 'analyze 'long-timeout
                                       "simulation.timeout is unusually high"
                                       #:path "simulation.timeout"
                                       #:actual timeout
                                       #:expected "<= 7200")
                     diags)))
  (when (and (integer? retry) (> retry 5))
    (set! diags (cons (make-diagnostic 'warning 'analyze 'high-retry
                                       "simulation.retry is high and may increase runtime"
                                       #:path "simulation.retry"
                                       #:actual retry
                                       #:expected "<= 5")
                     diags)))
  diags)