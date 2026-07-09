#lang racket

(require "diagnostics.rkt")

(provide read-datum-stream
         (struct-out reader-limits)
         default-reader-limits)

(struct reader-limits (max-file-size
                       max-datums
                       max-datum-size
                       max-depth
                       max-string-len
                       max-collection-len)
  #:transparent)

(define default-reader-limits
  (reader-limits 102400 250 4096 20 256 100))

(define (diagnose severity phase code message path actual expected suggestion)
  (make-diagnostic severity phase code message
                   #:path path
                   #:actual actual
                   #:expected expected
                   #:suggestion suggestion))

(define (safe+ values)
  (for/fold ([sum 0]) ([value (in-list values)])
    (+ sum value)))

(define (datum-size datum)
  (cond
    [(string? datum) (+ 1 (string-length datum))]
    [(bytes? datum) (+ 1 (bytes-length datum))]
    [(symbol? datum) (+ 1 (string-length (symbol->string datum)))]
    [(list? datum) (+ 1 (safe+ (map datum-size datum)))]
    [(vector? datum) (+ 1 (safe+ (map datum-size (vector->list datum))))]
    [(hash? datum)
     (+ 1 (safe+ (for/list ([(k v) (in-hash datum)])
                   (+ (datum-size k) (datum-size v)))))]
    [else 1]))

(define (value-length datum)
  (cond
    [(list? datum) (length datum)]
    [(vector? datum) (vector-length datum)]
    [(hash? datum) (hash-count datum)]
    [else #f]))

(define (validate-atom datum source limits diags)
  (define updated diags)
  (cond
    [(string? datum)
     (when (> (string-length datum) (reader-limits-max-string-len limits))
       (set! updated
             (cons (diagnose 'error 'read 'string-too-long
                             "string exceeded the configured length limit"
                             source
                             (string-length datum)
                             (reader-limits-max-string-len limits)
                             "shorten the string or move large content outside the config")
                   updated)))]
    [(symbol? datum)
     (when (> (string-length (symbol->string datum)) (reader-limits-max-string-len limits))
       (set! updated
             (cons (diagnose 'error 'read 'symbol-too-long
                             "symbol exceeded the configured length limit"
                             source
                             (string-length (symbol->string datum))
                             (reader-limits-max-string-len limits)
                             "use a shorter symbolic identifier")
                   updated)))]
    [(bytes? datum)
     (when (> (bytes-length datum) (reader-limits-max-string-len limits))
       (set! updated
             (cons (diagnose 'error 'read 'bytes-too-long
                             "bytes value exceeded the configured length limit"
                             source
                             (bytes-length datum)
                             (reader-limits-max-string-len limits)
                             "avoid embedding binary data in config files")
                   updated)))]
    [else (void)])
  updated)

(define (validate-datum datum source datum-index limits)
  (define diags '())
  (define total-size (datum-size datum))
  (when (> total-size (reader-limits-max-datum-size limits))
    (set! diags
          (cons (diagnose 'error 'read 'datum-too-large
                          "datum exceeded the configured size limit"
                          source
                          total-size
                          (reader-limits-max-datum-size limits)
                          "split the config into smaller declarations")
                diags)))
  (let walk ([value datum] [depth 1])
    (when (> depth (reader-limits-max-depth limits))
      (set! diags
            (cons (diagnose 'error 'read 'max-depth
                            "datum nesting exceeded the configured depth limit"
                            source
                            depth
                            (reader-limits-max-depth limits)
                            "flatten deeply nested config structures")
                  diags)))
    (define len (value-length value))
    (when (and len (> len (reader-limits-max-collection-len limits)))
      (set! diags
            (cons (diagnose 'error 'read 'collection-too-large
                            "collection exceeded the configured length limit"
                            source
                            len
                            (reader-limits-max-collection-len limits)
                            "split large collections into smaller referenced files")
                  diags)))
    (set! diags (validate-atom value source limits diags))
    (cond
      [(list? value)
       (for ([child (in-list value)])
         (walk child (+ depth 1)))]
      [(vector? value)
       (for ([child (in-vector value)])
         (walk child (+ depth 1)))]
      [(hash? value)
       (for ([(k v) (in-hash value)])
         (walk k (+ depth 1))
         (walk v (+ depth 1)))]
      [else (void)]))
  diags)

(define (read-datum-stream path #:limits [limits default-reader-limits])
  (define source (path->string path))
  (define diags '())
  (define datums '())
  (with-handlers ([exn:fail?
                   (lambda (e)
                     (values '()
                             (list (diagnose 'error 'read 'read-failed
                                             (exn-message e)
                                             source
                                             #f
                                             "valid Racket datum stream"
                                             "check parentheses, quoting, strings, and file permissions"))))])
    (define file-bytes (file->bytes path))
    (when (> (bytes-length file-bytes) (reader-limits-max-file-size limits))
      (set! diags
            (cons (diagnose 'error 'read 'file-too-large
                            "configuration file exceeded the configured size limit"
                            source
                            (bytes-length file-bytes)
                            (reader-limits-max-file-size limits)
                            "split the config into parent/include files")
                  diags)))
    (call-with-input-file path
      (lambda (in)
        (let loop ([count 0])
          (define next (read in))
          (cond
            [(eof-object? next) (void)]
            [else
             (set! datums (cons next datums))
             (set! diags (append (validate-datum next source (+ count 1) limits) diags))
             (when (>= count (reader-limits-max-datums limits))
               (set! diags
                     (cons (diagnose 'error 'read 'too-many-datums
                                     "configuration contained too many top-level datums"
                                     source
                                     (+ count 1)
                                     (reader-limits-max-datums limits)
                                     "split the file or remove repeated declarations")
                           diags)))
             (loop (+ count 1))]))))
    (values (reverse datums) (reverse diags))))