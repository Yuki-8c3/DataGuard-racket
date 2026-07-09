#lang racket

(require "diagnostics.rkt")

(provide (struct-out cli-options)
         parse-cli
         show-help
         show-config-help
         cli-mode)

(struct cli-options (config help config-help debug dry-run mock validate mode diagnostics) #:transparent)

(define (cli-diagnostic code message actual expected suggestion)
  (make-diagnostic 'error 'cli code message
                   #:actual actual
                   #:expected expected
                   #:suggestion suggestion))

(define (selected-modes validate dry-run mock)
  (filter values
          (list (and validate 'validate)
                (and dry-run 'dry-run)
                (and mock 'mock))))

(define (determine-mode validate dry-run mock diagnostics)
  (cond
    [(not (null? diagnostics)) 'invalid]
    [(> (length (selected-modes validate dry-run mock)) 1) 'invalid]
    [validate 'validate]
    [dry-run 'dry-run]
    [mock 'mock]
    [else 'normal]))

(define (finalize config help config-help debug dry-run mock validate diagnostics)
  (define mode-conflict-diags
    (if (> (length (selected-modes validate dry-run mock)) 1)
        (list (cli-diagnostic 'mode-conflict
                              "only one run mode can be selected"
                              (selected-modes validate dry-run mock)
                              "one of validate, dry-run, mock, or normal"
                              "remove the extra mode flags"))
        '()))
  (define all-diags (append diagnostics mode-conflict-diags))
  (cli-options config help config-help debug dry-run mock validate
               (determine-mode validate dry-run mock all-diags)
               all-diags))

(define (parse-cli argv)
  (let loop ([args (vector->list argv)]
             [config #f]
             [help #f]
             [config-help #f]
             [debug #f]
             [dry-run #f]
             [mock #f]
             [validate #f]
             [diagnostics '()])
    (cond
      [(null? args)
       (finalize config help config-help debug dry-run mock validate (reverse diagnostics))]
      [(equal? (car args) "--config")
       (cond
         [(null? (cdr args))
          (finalize config help config-help debug dry-run mock validate
                    (reverse (cons (cli-diagnostic 'missing-config-value
                                                   "--config requires a path value"
                                                   "--config"
                                                   "path"
                                                   "provide a config path after --config")
                                   diagnostics)))]
         [(string-prefix? (cadr args) "--")
          (loop (cdr args) config help config-help debug dry-run mock validate
                (cons (cli-diagnostic 'missing-config-value
                                      "--config requires a path value"
                                      "--config"
                                      "path"
                                      "provide a config path after --config")
                      diagnostics))]
         [else
          (loop (cddr args) (cadr args) help config-help debug dry-run mock validate diagnostics)])]
      [(equal? (car args) "--help")
       (loop (cdr args) config #t config-help debug dry-run mock validate diagnostics)]
      [(equal? (car args) "--config-help")
       (loop (cdr args) config help #t debug dry-run mock validate diagnostics)]
      [(equal? (car args) "--debug")
       (loop (cdr args) config help config-help #t dry-run mock validate diagnostics)]
      [(equal? (car args) "--dry-run")
       (loop (cdr args) config help config-help debug #t mock validate diagnostics)]
      [(equal? (car args) "--mock")
       (loop (cdr args) config help config-help debug dry-run #t validate diagnostics)]
      [(equal? (car args) "--validate")
       (loop (cdr args) config help config-help debug dry-run mock #t diagnostics)]
      [else
       (loop (cdr args) config help config-help debug dry-run mock validate
             (cons (cli-diagnostic 'unknown-argument
                                   "unknown command-line argument"
                                   (car args)
                                   "known DatumGuard option"
                                   "run --help to list supported options")
                   diagnostics))])))

(define (cli-mode cli)
  (cli-options-mode cli))

(define (show-help)
  (displayln "DatumGuard usage:")
  (displayln "  --config PATH")
  (displayln "  --debug")
  (displayln "  --dry-run")
  (displayln "  --mock")
  (displayln "  --validate")
  (displayln "  --help")
  (displayln "  --config-help"))

(define (show-config-help)
  (displayln "Configuration schema and help are implemented as a scaffold and can be extended with a schema registry."))