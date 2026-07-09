#lang racket

(require "reader.rkt"
         "parser.rkt"
         "diagnostics.rkt")

(provide expand-config
         expand-config/report
         (struct-out config-layer)
         (struct-out expand-limits)
         default-expand-limits)

(struct config-layer (path entries chain kind) #:transparent)
(struct expand-limits (max-depth max-files max-total-bytes max-layers) #:transparent)
(struct expand-state (file-count total-bytes layer-count) #:transparent)

(define default-expand-limits
  (expand-limits 20 100 1048576 500))

(define (make-state)
  (expand-state (box 0) (box 0) (box 0)))

(define (canonical-path-string path)
  (string-replace (path->string (simplify-path (expand-user-path path))) "\\" "/"))

(define (path-under-root? path root)
  (define p-str (canonical-path-string path))
  (define r-str (canonical-path-string root))
  (define r-prefix (if (string-suffix? r-str "/") r-str (string-append r-str "/")))
  (or (string=? p-str r-str)
      (string-prefix? p-str r-prefix)))

(define (diagnose severity phase code message path actual expected suggestion source)
  (make-diagnostic severity phase code message
                   #:path path
                   #:actual actual
                   #:expected expected
                   #:suggestion suggestion
                   #:source source))

(define (path-like? value)
  (or (path? value) (string? value)))

(define (resolve-target current-file target)
  (define-values (current-dir _name _must-be-dir?)
    (split-path (simplify-path (path->complete-path current-file))))
  (define target-path (if (path? target) target (string->path target)))
  (define candidate (if (absolute-path? target-path)
                        target-path
                        (build-path current-dir target-path)))
  (simplify-path candidate))

(define (format-layer path entries chain kind)
  (config-layer path entries chain kind))

(define (ast->hash node)
  (cond
    [(ast-node? node)
     (case (ast-node-kind node)
       [(field) (hash (ast-node-name node) (ast-node-value node))]
       [(section)
        (define entries (make-hash))
        (for ([child (in-list (ast-node-children node))])
          (for ([(k v) (in-hash (ast->hash child))])
            (hash-set! entries k v)))
        (hash (ast-node-name node) (make-immutable-hash (hash->list entries)))]
       [else (hash)])]
    [else (hash)]))

(define (reserve-file-budget! path limits state diags)
  (define next-count (+ 1 (unbox (expand-state-file-count state))))
  (set-box! (expand-state-file-count state) next-count)
  (define next-diags diags)
  (define allowed? #t)
  (when (> next-count (expand-limits-max-files limits))
    (set! allowed? #f)
    (set! next-diags
          (cons (diagnose 'error 'expand 'too-many-files
                          "configuration expansion loaded too many files"
                          (path->string path)
                          next-count
                          (expand-limits-max-files limits)
                          "reduce include/extends/reference fan-out"
                          #f)
                next-diags)))
  (when (file-exists? path)
    (define bytes (file-size path))
    (define next-bytes (+ bytes (unbox (expand-state-total-bytes state))))
    (when (> next-bytes (expand-limits-max-total-bytes limits))
      (set! allowed? #f)
      (set! next-diags
            (cons (diagnose 'error 'expand 'total-bytes-exceeded
                            "configuration expansion exceeded the total read byte limit"
                            (path->string path)
                            next-bytes
                            (expand-limits-max-total-bytes limits)
                            "split or remove large referenced configuration files"
                            #f)
                  next-diags)))
    (when allowed?
      (set-box! (expand-state-total-bytes state) next-bytes)))
  (values next-diags allowed?))

(define (increment-layer-budget! path limits state diags)
  (define next-count (+ 1 (unbox (expand-state-layer-count state))))
  (set-box! (expand-state-layer-count state) next-count)
  (if (> next-count (expand-limits-max-layers limits))
      (cons (diagnose 'error 'expand 'too-many-layers
                      "configuration expansion produced too many layers"
                      (path->string path)
                      next-count
                      (expand-limits-max-layers limits)
                      "reduce recursive includes and references"
                      #f)
            diags)
      diags))

(define (expand-config/report path
                              [diags '()]
                              [stack (list path)]
                              [chain '()]
                              #:root [root (current-directory)]
                              #:limits [limits default-expand-limits]
                              #:state [state (make-state)]
                              #:kind [kind 'current])
  (define resolved-path (simplify-path (path->complete-path path)))
  (define resolved-root (simplify-path (path->complete-path root)))
  (define normalized-stack (map (lambda (p) (simplify-path (path->complete-path p))) stack))
  (define source (path->string resolved-path))
  (define next-diags diags)
  (define layers '())
  (define current-hash (make-hash))
  (cond
    [(> (length normalized-stack) (expand-limits-max-depth limits))
     (values '()
             (cons (diagnose 'error 'expand 'max-depth
                             "configuration expansion exceeded the recursion depth limit"
                             source
                             (length normalized-stack)
                             (expand-limits-max-depth limits)
                             "remove recursive inheritance or flatten the configuration tree"
                             #f)
                   next-diags))]
    [(not (path-under-root? resolved-path resolved-root))
     (values '()
             (cons (diagnose 'error 'expand 'path-outside-root
                             "configuration reference escapes the allowed root"
                             source
                             (path->string resolved-path)
                             (path->string resolved-root)
                             "move referenced files under the configured root"
                             #f)
                   next-diags))]
    [else
     (let-values ([(budget-diags can-read?) (reserve-file-budget! resolved-path limits state next-diags)])
       (set! next-diags budget-diags)
       (if (not can-read?)
           (values layers next-diags)
           (let-values ([(datums read-diags) (read-datum-stream resolved-path)])
             (define-values (nodes parse-diags) (parse-stream/report datums resolved-path))
             (set! next-diags (append next-diags read-diags parse-diags))
             (for ([node (in-list nodes)])
               (case (ast-node-kind node)
                 [(directive)
                  (define target-value (ast-node-value node))
                  (cond
                    [(not (path-like? target-value))
                     (set! next-diags
                           (cons (diagnose 'error 'expand 'invalid-reference-target
                                           "configuration directive target must be a string or path"
                                           source
                                           target-value
                                           "relative or absolute path string"
                                           "write directives like (include \"other.rktd\")"
                                           source)
                                 next-diags))]
                    [else
                     (define target (resolve-target resolved-path target-value))
                     (cond
                       [(member target normalized-stack)
                        (set! next-diags
                              (cons (diagnose 'error 'expand 'cycle-detected
                                              "configuration cycle detected"
                                              (path->string target)
                                              (reverse (map path->string (cons target normalized-stack)))
                                              "acyclic include/extends/reference chain"
                                              "remove one edge from the recursive reference chain"
                                              source)
                                    next-diags))]
                       [(not (file-exists? target))
                        (set! next-diags
                              (cons (diagnose 'error 'expand 'missing-reference
                                              "configuration reference could not be resolved"
                                              (path->string target)
                                              target-value
                                              "existing config file"
                                              "check the path relative to the referencing file"
                                              source)
                                    next-diags))]
                       [else
                        (define-values (child-layers child-diags)
                          (expand-config/report target next-diags (cons target normalized-stack) (cons source chain)
                                                #:root resolved-root
                                                #:limits limits
                                                #:state state
                                                #:kind (ast-node-name node)))
                        (set! layers (append layers child-layers))
                        (set! next-diags child-diags)])])]
                 [(section)
                  (define section-hash (ast->hash node))
                  (for ([(k v) (in-hash section-hash)])
                    (hash-set! current-hash k v))]
                 [else (void)]))
             (set! next-diags (increment-layer-budget! resolved-path limits state next-diags))
             (values (append layers (list (format-layer resolved-path (make-immutable-hash (hash->list current-hash)) chain kind)))
                     next-diags))))]))

(define (expand-config path diags [stack (list path)] [chain '()])
  (define-values (layers _diags) (expand-config/report path diags stack chain))
  layers)