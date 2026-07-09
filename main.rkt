#lang racket

(require "config/cli.rkt"
         "config/path-policy.rkt"
         "config/reader.rkt"
         "config/parser.rkt"
         "config/resolver.rkt"
         "config/merger.rkt"
         "config/validator.rkt"
         "config/analyzer.rkt"
         "config/runtime.rkt"
         "config/diagnostics.rkt"
         "config/schema.rkt")

(define (display-debug-layers layers)
  (displayln "--- debug: expanded layers ---")
  (for ([layer (in-list layers)] [index (in-naturals 1)])
    (displayln (format "~a. ~a" index (config-layer-path layer)))
    (when (pair? (config-layer-chain layer))
      (displayln (format "   chain: ~a" (string-join (reverse (config-layer-chain layer)) " -> "))))))

(define (display-debug-traces traces)
  (displayln "--- debug: merge trace ---")
  (for ([trace (in-list traces)])
    (displayln (override-trace->string trace))))

(define (run-pipeline cli)
  (define root (current-directory))
  (define config-path (resolve-config-path (cli-options-config cli) root))
  (define-values (layers expand-diags) (expand-config/report config-path))
  (define diags expand-diags)
  (define-values (merged merge-traces merge-diags) (merge-layers/checked layers default-schema))
  (define validation-diags (validate-config merged))
  (define warning-diags (analyze-config merged))
  (define all-diags (append diags merge-diags validation-diags warning-diags))

  (displayln "=== DatumGuard configuration report ===")
  (displayln (format "config: ~a" config-path))
  (displayln (format "mode: ~a" (cli-mode cli)))

  (displayln "--- diagnostics ---")
  (for ([d (in-list all-diags)])
    (displayln (diagnostic->string d)))

  (when (cli-options-debug cli)
    (display-debug-layers layers)
    (display-debug-traces merge-traces))

  (displayln "--- merged config ---")
  (for ([entry (in-list (sort (hash->list merged) string<? #:key (lambda (p) (symbol->string (car p)))))] )
    (displayln (format "~a = ~a" (car entry) (config-value-value (cdr entry)))))

  (void (run-mode merged (cli-mode cli) all-diags)))

(define (display-cli-diagnostics cli)
  (displayln "=== DatumGuard command-line diagnostics ===")
  (for ([d (in-list (cli-options-diagnostics cli))])
    (displayln (diagnostic->string d))))

(provide main run-pipeline)

(define (main)
  (define cli (parse-cli (current-command-line-arguments)))
  (cond
    [(cli-options-help cli) (show-help)]
    [(cli-options-config-help cli) (show-config-help)]
    [(pair? (cli-options-diagnostics cli))
     (display-cli-diagnostics cli)
     (show-help)]
    [(not (cli-options-config cli))
     (displayln "error: --config PATH is required")
     (show-help)]
    [else (run-pipeline cli)]))

(module+ main
  (main))