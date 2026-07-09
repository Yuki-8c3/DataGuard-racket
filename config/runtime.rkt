#lang racket

(require "planner.rkt"
         "diagnostics.rkt")

(provide run-mode
         decide-run
         has-errors?
         (struct-out execution-result))

(struct execution-result (mode status plan dependencies side-effects? message) #:transparent)

(define (has-errors? diags)
  (for/or ([d (in-list diags)])
    (eq? (diagnostic-severity d) 'error)))

(define fake-dependencies
  '(fake-scheduler fake-database fake-object-storage fake-model-service))

(define real-dependencies
  '(real-scheduler real-database real-object-storage real-model-service))

(define plan-only-dependencies
  '(plan-only-scheduler plan-only-database plan-only-object-storage plan-only-model-service))

(define (decide-run merged mode diags)
  (cond
    [(and (has-errors? diags) (not (equal? mode 'validate)))
     (execution-result mode 'blocked '() '() #f
                       "execution blocked because configuration errors were reported")]
    [(equal? mode 'validate)
     (execution-result mode 'validated '() '() #f
                       "validation completed; no task execution performed")]
    [(equal? mode 'dry-run)
     (execution-result mode 'planned (plan-run merged) plan-only-dependencies #f
                       "dry-run generated an execution plan without side effects")]
    [(equal? mode 'mock)
     (execution-result mode 'mock-executed (plan-run merged) fake-dependencies #f
                       "mock run used fake dependencies and produced no real side effects")]
    [(equal? mode 'normal)
     (execution-result mode 'ready (plan-run merged) real-dependencies #t
                       "normal run would use real dependencies")]
    [else
     (execution-result mode 'invalid '() '() #f
                       "unknown execution mode")]))

(define (display-result result)
  (displayln (format "running mode: ~a" (execution-result-mode result)))
  (displayln (execution-result-message result))
  (when (pair? (execution-result-dependencies result))
    (displayln (format "dependencies: ~a" (execution-result-dependencies result))))
  (displayln (format "side effects allowed: ~a" (execution-result-side-effects? result)))
  (when (pair? (execution-result-plan result))
    (displayln "--- execution plan ---")
    (for ([entry (in-list (execution-result-plan result))])
      (displayln entry))))

(define (run-mode merged mode diags)
  (define result (decide-run merged mode diags))
  (display-result result)
  result)