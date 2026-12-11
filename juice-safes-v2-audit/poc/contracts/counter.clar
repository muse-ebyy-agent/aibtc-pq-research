(define-data-var counter uint u0)
(define-public (add (n uint)) (begin (var-set counter (+ (var-get counter) n)) (ok (var-get counter))))
