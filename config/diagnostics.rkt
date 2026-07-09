#lang racket

(provide (struct-out diagnostic)
         make-diagnostic
         diagnostic->string)

(struct diagnostic (severity phase code message location path actual expected suggestion source) #:transparent)

(define (make-diagnostic severity phase code message
                         #:location [location #f]
                         #:path [path #f]
                         #:actual [actual #f]
                         #:expected [expected #f]
                         #:suggestion [suggestion #f]
                         #:source [source #f])
  (diagnostic severity phase code message location path actual expected suggestion source))

(define (present? value)
  (and value (not (equal? value ""))))

(define (append-detail parts label value)
  (if (present? value)
      (append parts (list (format "~a=~s" label value)))
      parts))

(define (diagnostic->string d)
  (define parts
    (list
     (format "~a" (diagnostic-severity d))
     (format "[~a]" (diagnostic-phase d))
     (format "~a" (diagnostic-code d))
     (diagnostic-message d)))
  (define with-details
    (append-detail
     (append-detail
      (append-detail
       (append-detail
        (append-detail
         (append-detail parts "location" (diagnostic-location d))
         "path" (diagnostic-path d))
        "actual" (diagnostic-actual d))
       "expected" (diagnostic-expected d))
      "source" (diagnostic-source d))
     "suggestion" (diagnostic-suggestion d)))
  (string-join with-details " "))