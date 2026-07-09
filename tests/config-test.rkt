#lang racket

(require rackunit
         racket/runtime-path
         "../config/analyzer.rkt"
         "../config/cli.rkt"
         "../config/diagnostics.rkt"
         "../config/reader.rkt"
         "../config/parser.rkt"
         "../config/resolver.rkt"
         "../config/runtime.rkt"
         "../config/schema.rkt"
         "../config/merger.rkt"
         "../config/validator.rkt"
         (prefix-in app: "../main.rkt"))

(define-runtime-path sample-config "../examples/sample-config.rktd")
(define-runtime-path project-root "..")
(define-runtime-path fixtures-root "fixtures")
(define-runtime-path missing-required-config "fixtures/missing-required.rktd")
(define-runtime-path invalid-type-config "fixtures/invalid-type.rktd")
(define-runtime-path invalid-enum-config "fixtures/invalid-enum.rktd")
(define-runtime-path missing-reference-config "fixtures/missing-reference.rktd")
(define-runtime-path cycle-config "fixtures/cycle-a.rktd")
(define-runtime-path malformed-directive-config "fixtures/malformed-directive.rktd")
(define-runtime-path path-escape-config "fixtures/path-escape.rktd")
(define-runtime-path unknown-field-config "fixtures/unknown-field.rktd")
(define-runtime-path warning-config "fixtures/warning.rktd")
(define-runtime-path custom-schema-file "fixtures/custom-schema.rktd")
(define-runtime-path bad-schema-file "fixtures/bad-schema.rktd")
(define-runtime-path malformed-schema-file "fixtures/schema-malformed-schema.rktd")
(define-runtime-path malformed-field-file "fixtures/schema-malformed-field.rktd")
(define-runtime-path unknown-rule-file "fixtures/schema-unknown-rule.rktd")
(define-runtime-path invalid-field-path-file "fixtures/schema-invalid-field-path.rktd")
(define-runtime-path semantic-no-current-config "fixtures/semantic-no-current.rktd")
(define-runtime-path semantic-with-current-config "fixtures/semantic-with-current.rktd")
(define-runtime-path forbid-merge-schema-file "fixtures/forbid-merge-schema.rktd")

(define (has-diagnostic-code? diags code)
  (for/or ([diag (in-list diags)])
    (eq? (diagnostic-code diag) code)))

(define (diagnostic-by-code diags code)
  (for/first ([diag (in-list diags)]
              #:when (eq? (diagnostic-code diag) code))
    diag))

(define (load-merged path [root project-root])
  (define-values (layers expand-diags) (expand-config/report path #:root root))
  (values (merge-layers layers) expand-diags))

(define (load-diagnostics path [root project-root])
  (define-values (merged expand-diags) (load-merged path root))
  (append expand-diags (validate-config merged) (analyze-config merged)))
(define (trace-for-path traces path)
  (for/list ([trace (in-list traces)]
             #:when (eq? (override-trace-path trace) path))
    trace))

(define (override-trace? trace)
  (and (override-trace-from trace) (override-trace-to trace)))
(define (run-main-output . args)
  (define out (open-output-string))
  (parameterize ([current-command-line-arguments (list->vector args)]
                 [current-output-port out]
                 [current-directory project-root])
    (app:main))
  (get-output-string out))

(define (output-has? output pattern)
  (regexp-match? pattern output))


(test-case
 "cli reports unknown arguments"
 (define cli (parse-cli (vector "--wat")))
 (check-equal? (cli-mode cli) 'invalid)
 (check-true (has-diagnostic-code? (cli-options-diagnostics cli) 'unknown-argument)))

(test-case
 "cli reports missing config value"
 (define cli (parse-cli (vector "--config")))
 (check-equal? (cli-mode cli) 'invalid)
 (check-true (has-diagnostic-code? (cli-options-diagnostics cli) 'missing-config-value)))

(test-case
 "cli reports conflicting modes"
 (define cli (parse-cli (vector "--config" "examples/sample-config.rktd" "--validate" "--mock")))
 (check-equal? (cli-mode cli) 'invalid)
 (check-true (has-diagnostic-code? (cli-options-diagnostics cli) 'mode-conflict)))

(test-case
 "cli accepts one explicit mode and debug"
 (define cli (parse-cli (vector "--config" "examples/sample-config.rktd" "--validate" "--debug")))
 (check-equal? (cli-mode cli) 'validate)
 (check-true (cli-options-debug cli))
 (check-equal? (cli-options-diagnostics cli) '()))
(test-case
 "reads a simple datum stream"
 (define-values (datums diags) (read-datum-stream sample-config))
 (check-true (list? datums))
 (check-equal? (length datums) 5)
 (check-false (has-diagnostic-code? diags 'read-failed)))

(test-case
 "reader enforces recursive datum depth"
 (define-values (_datums diags)
   (read-datum-stream sample-config
                      #:limits (reader-limits 102400 250 4096 2 256 100)))
 (check-true (has-diagnostic-code? diags 'max-depth)))

(test-case
 "parses a section into an AST"
 (define ast (parse-stream (list '(simulation (timeout 3600))) "test.rktd"))
 (check-equal? (ast-node-kind (car ast)) 'section))

(test-case
 "reports malformed directives without crashing"
 (define-values (nodes diags) (parse-stream/report (list '(include)) "bad.rktd"))
 (check-equal? (ast-node-kind (car nodes)) 'directive)
 (check-true (has-diagnostic-code? diags 'malformed-directive)))

(test-case
 "expands referenced configs"
 (define-values (layers expand-diags) (expand-config/report sample-config #:root project-root))
 (check-true (list? layers))
 (check-false (has-diagnostic-code? expand-diags 'path-outside-root)))

(test-case
 "reports expansion depth limit"
 (define-values (_layers diags)
   (expand-config/report sample-config #:root project-root #:limits (expand-limits 1 100 1048576 500)))
 (check-true (has-diagnostic-code? diags 'max-depth)))

(test-case
 "reports missing references"
 (define diags (load-diagnostics missing-reference-config fixtures-root))
 (check-true (has-diagnostic-code? diags 'missing-reference)))

(test-case
 "reports cyclic references"
 (define diags (load-diagnostics cycle-config fixtures-root))
 (check-true (has-diagnostic-code? diags 'cycle-detected)))

(test-case
 "reports path escapes"
 (define diags (load-diagnostics path-escape-config fixtures-root))
 (check-true (has-diagnostic-code? diags 'path-outside-root)))


(test-case
 "resolver tags layer kinds for directive semantics"
 (define-values (layers expand-diags) (expand-config/report semantic-with-current-config #:root fixtures-root))
 (check-equal? expand-diags '())
 (define kinds (map config-layer-kind layers))
 (check-not-false (member 'reference kinds))
 (check-not-false (member 'extends kinds))
 (check-not-false (member 'include kinds))
 (check-not-false (member 'current kinds)))

(test-case
 "merge priority applies reference before extends before include"
 (define-values (layers expand-diags) (expand-config/report semantic-no-current-config #:root fixtures-root))
 (check-equal? expand-diags '())
 (define merged (merge-layers layers))
 (check-equal? (config-value-value (hash-ref merged 'simulation.timeout)) 2400))


(test-case
 "merge policy can forbid overriding protected fields"
 (define forbid-schema (load-schema forbid-merge-schema-file))
 (define-values (layers expand-diags) (expand-config/report semantic-with-current-config #:root fixtures-root))
 (check-equal? expand-diags '())
 (define-values (merged _traces merge-diags) (merge-layers/checked layers forbid-schema))
 (check-true (has-diagnostic-code? merge-diags 'merge-forbidden))
 (check-equal? (config-value-value (hash-ref merged 'simulation.timeout)) 60))
(test-case
 "merge priority applies current user config last"
 (define-values (layers expand-diags) (expand-config/report semantic-with-current-config #:root fixtures-root))
 (check-equal? expand-diags '())
 (define-values (merged traces) (merge-layers/report layers))
 (check-equal? (config-value-value (hash-ref merged 'simulation.timeout)) 3600)
 (define timeout-overrides (filter override-trace? (trace-for-path traces 'simulation.timeout)))
 (check-equal? (config-value-value (override-trace-to (last timeout-overrides))) 3600))
(test-case
 "merges expanded configs"
 (define-values (layers expand-diags) (expand-config/report sample-config #:root project-root))
 (check-equal? expand-diags '())
 (define merged (merge-layers layers))
 (check-equal? (config-value-value (hash-ref merged 'model.version)) "v1.2")
 (check-equal? (config-value-value (hash-ref merged 'simulation.timeout)) 3600))


(test-case
 "merge report records override chains"
 (define-values (layers expand-diags) (expand-config/report sample-config #:root project-root))
 (check-equal? expand-diags '())
 (define-values (merged traces) (merge-layers/report layers))
 (check-equal? (config-value-value (hash-ref merged 'simulation.timeout)) 3600)
 (define timeout-overrides (filter override-trace? (trace-for-path traces 'simulation.timeout)))
 (check-true (pair? timeout-overrides))
 (define final-timeout-trace (last timeout-overrides))
 (check-equal? (config-value-value (override-trace-from final-timeout-trace)) 1800)
 (check-equal? (config-value-value (override-trace-to final-timeout-trace)) 3600)
 (check-true (regexp-match? #rx"changed from" (override-trace->string final-timeout-trace))))

(test-case
 "loads default schema from a datum file"
 (check-true (hash-has-key? default-schema "simulation.timeout"))
 (check-equal? (hash-ref (hash-ref default-schema "model.runtime") 'enum) '(torch tensorflow)))

(test-case
 "reports malformed schema rules"
 (define-values (_schema diags) (load-schema/report bad-schema-file))
 (check-true (has-diagnostic-code? diags 'invalid-rule-value)))

(test-case
 "validator accepts an explicit external schema"
 (define custom-schema (load-schema custom-schema-file))
 (define merged (hash 'custom.enabled (config-value 'yes "custom.rktd")))
 (check-equal? (validate-config merged custom-schema) '()))
(test-case
 "validates known schema"
 (define merged (hash 'model.version (config-value "v1.2" "sample")
                      'model.runtime (config-value 'torch "sample")
                      'simulation.scenario-set (config-value 'city "sample")
                      'simulation.timeout (config-value 3600 "sample")
                      'simulation.retry (config-value 3 "sample")))
 (check-equal? (validate-config merged) '()))

(test-case
 "reports missing required fields"
 (define diags (load-diagnostics missing-required-config fixtures-root))
 (check-true (has-diagnostic-code? diags 'missing-field)))

(test-case
 "reports invalid field types"
 (define diags (load-diagnostics invalid-type-config fixtures-root))
 (check-true (has-diagnostic-code? diags 'invalid-type)))

(test-case
 "reports invalid enum values"
 (define diags (load-diagnostics invalid-enum-config fixtures-root))
 (check-true (has-diagnostic-code? diags 'invalid-enum)))

(test-case
 "reports unknown fields"
 (define diags (load-diagnostics unknown-field-config fixtures-root))
 (check-true (has-diagnostic-code? diags 'unknown-field)))

(test-case
 "reports warnings without validation errors"
 (define diags (load-diagnostics warning-config fixtures-root))
 (check-true (has-diagnostic-code? diags 'long-timeout))
 (check-true (has-diagnostic-code? diags 'high-retry))
 (check-false (for/or ([diag (in-list diags)])
                (eq? (diagnostic-severity diag) 'error))))

(test-case
 "diagnostic strings include actionable details"
 (define diags (load-diagnostics invalid-type-config fixtures-root))
 (define rendered (diagnostic->string (diagnostic-by-code diags 'invalid-type)))
 (check-true (regexp-match? #rx"actual=" rendered))
 (check-true (regexp-match? #rx"expected=" rendered))
 (check-true (regexp-match? #rx"suggestion=" rendered)))
(define valid-runtime-merged
  (hash 'model.version (config-value "v1.2" "sample")
        'model.runtime (config-value 'torch "sample")
        'simulation.scenario-set (config-value 'city "sample")
        'simulation.timeout (config-value 3600 "sample")
        'simulation.retry (config-value 3 "sample")))

(test-case
 "validate mode performs no execution planning"
 (define result (decide-run valid-runtime-merged 'validate '()))
 (check-equal? (execution-result-status result) 'validated)
 (check-equal? (execution-result-plan result) '())
 (check-false (execution-result-side-effects? result)))

(test-case
 "dry-run mode produces a plan without side effects"
 (define result (decide-run valid-runtime-merged 'dry-run '()))
 (check-equal? (execution-result-status result) 'planned)
 (check-true (pair? (execution-result-plan result)))
 (check-false (execution-result-side-effects? result)))

(test-case
 "mock mode uses fake dependencies without side effects"
 (define result (decide-run valid-runtime-merged 'mock '()))
 (check-equal? (execution-result-status result) 'mock-executed)
 (check-not-false (member 'fake-scheduler (execution-result-dependencies result)))
 (check-false (execution-result-side-effects? result)))

(test-case
 "normal mode is the only mode that allows side effects"
 (define result (decide-run valid-runtime-merged 'normal '()))
 (check-equal? (execution-result-status result) 'ready)
 (check-true (execution-result-side-effects? result)))

(test-case
 "runtime blocks non-validate modes when errors exist"
 (define error-diags
   (list (make-diagnostic 'error 'validate 'invalid-type "bad")))
 (define result (decide-run valid-runtime-merged 'normal error-diags))
 (check-equal? (execution-result-status result) 'blocked)
 (check-false (execution-result-side-effects? result)))
(test-case
 "reader reports file size limit"
 (define-values (_datums diags)
   (read-datum-stream sample-config
                      #:limits (reader-limits 1 250 4096 20 256 100)))
 (check-true (has-diagnostic-code? diags 'file-too-large)))

(test-case
 "reader reports datum size limit"
 (define-values (_datums diags)
   (read-datum-stream sample-config
                      #:limits (reader-limits 102400 250 2 20 256 100)))
 (check-true (has-diagnostic-code? diags 'datum-too-large)))

(test-case
 "reader reports too many datums"
 (define-values (_datums diags)
   (read-datum-stream sample-config
                      #:limits (reader-limits 102400 1 4096 20 256 100)))
 (check-true (has-diagnostic-code? diags 'too-many-datums)))

(test-case
 "reader reports collection length limit"
 (define-values (_datums diags)
   (read-datum-stream sample-config
                      #:limits (reader-limits 102400 250 4096 20 256 1)))
 (check-true (has-diagnostic-code? diags 'collection-too-large)))

(test-case
 "reader reports string length limit"
 (define-values (_datums diags)
   (read-datum-stream sample-config
                      #:limits (reader-limits 102400 250 4096 20 2 100)))
 (check-true (has-diagnostic-code? diags 'string-too-long)))

(test-case
 "resolver reports max files limit"
 (define-values (_layers diags)
   (expand-config/report sample-config #:root project-root #:limits (expand-limits 20 1 1048576 500)))
 (check-true (has-diagnostic-code? diags 'too-many-files)))

(test-case
 "resolver reports total byte limit"
 (define-values (_layers diags)
   (expand-config/report sample-config #:root project-root #:limits (expand-limits 20 100 1 500)))
 (check-true (has-diagnostic-code? diags 'total-bytes-exceeded)))

(test-case
 "resolver reports max layer limit"
 (define-values (_layers diags)
   (expand-config/report sample-config #:root project-root #:limits (expand-limits 20 100 1048576 1)))
 (check-true (has-diagnostic-code? diags 'too-many-layers)))

(test-case
 "schema loader reports malformed top-level schema"
 (define-values (_schema diags) (load-schema/report malformed-schema-file))
 (check-true (has-diagnostic-code? diags 'malformed-schema)))

(test-case
 "schema loader reports malformed field declarations"
 (define-values (_schema diags) (load-schema/report malformed-field-file))
 (check-true (has-diagnostic-code? diags 'malformed-field)))

(test-case
 "schema loader reports unknown rule keys"
 (define-values (_schema diags) (load-schema/report unknown-rule-file))
 (check-true (has-diagnostic-code? diags 'unknown-rule)))

(test-case
 "schema loader reports invalid field paths"
 (define-values (_schema diags) (load-schema/report invalid-field-path-file))
 (check-true (has-diagnostic-code? diags 'invalid-field-path)))

(test-case
 "main debug output includes expanded layers and merge trace"
 (define output (run-main-output "--config" (path->string sample-config) "--validate" "--debug"))
 (check-true (output-has? output #rx"--- debug: expanded layers ---"))
 (check-true (output-has? output #rx"--- debug: merge trace ---"))
 (check-true (output-has? output #rx"simulation.timeout changed from")))

(test-case
 "main reports CLI diagnostics end-to-end"
 (define output (run-main-output "--wat"))
 (check-true (output-has? output #rx"DatumGuard command-line diagnostics"))
 (check-true (output-has? output #rx"unknown-argument")))

(test-case
 "main dry-run output is end-to-end tested"
 (define output (run-main-output "--config" (path->string sample-config) "--dry-run"))
 (check-true (output-has? output #rx"dry-run generated an execution plan"))
 (check-true (output-has? output #rx"side effects allowed: #f"))
 (check-true (output-has? output #rx"plan-only-scheduler")))

(test-case
 "main mock output is end-to-end tested"
 (define output (run-main-output "--config" (path->string sample-config) "--mock"))
 (check-true (output-has? output #rx"mock run used fake dependencies"))
 (check-true (output-has? output #rx"fake-scheduler"))
 (check-true (output-has? output #rx"side effects allowed: #f")))