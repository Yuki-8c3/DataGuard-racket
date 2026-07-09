#lang racket

(provide plan-run)

(define (plan-run merged)
  (list
   (cons 'actions
         (list
          (list 'create-task 'simulation)
          (list 'use-resource 'model.runtime)
          (list 'write-report 'output)))))