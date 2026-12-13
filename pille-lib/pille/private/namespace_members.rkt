#lang racket/base

;; Reads a namespace's members from its binding, which Rhombus doesn't offer
;; a way to do. This depends on how Rhombus represents a namespace: as portal
;; syntax of the form `(nspace self-id extends [key val . rule] ...)`, where
;; each `rule` says which spaces `val` stands for `key` in (see Rhombus's
;; "private/amalgam/name-root.rkt").
;;
;; Only members that the namespace form's own `export` declares are there;
;; extensions, such as those that `def N.x` defines, are separate bindings.

(require syntax/parse/pre)

(provide namespace-members)

;; For the namespace bound to `id` (in the `namespace` space), maps each
;; member that's bound in any of `spaces` (symbols, or #f for the default
;; space) to a list of those spaces
(define (namespace-members id spaces)
  (define portal
    (identifier-binding-portal-syntax
     ((make-interned-syntax-introducer 'rhombus/namespace) id 'add)
     (syntax-local-phase-level)))
  (syntax-parse portal
    #:datum-literals (nspace)
    [(nspace _ _ [key val . rule] ...)
     (for*/hasheq ([(key val rule) (in-parallel (syntax->list #'(key ...))
                                                (syntax->list #'(val ...))
                                                (syntax->list #'(rule ...)))]
                   #:when (syntax-e key)
                   [key-spaces
                    (in-value
                     (for/list ([space (in-list spaces)]
                                #:do [(define id (rule-id rule val space))]
                                #:when (and id (bound-in-space? id space)))
                       space))]
                   #:unless (null? key-spaces))
       (values (syntax-e key) key-spaces))]
    [_ #hasheq()]))

;; The identifier that `rule` gives `val` in `space`, if any
(define (rule-id rule val space)
  (syntax-parse rule
    [() val]
    [(#:space ([sp sp-id] ...) . rest)
     (or (for/or ([sp (in-list (syntax->datum #'(sp ...)))]
                  [sp-id (in-list (syntax->list #'(sp-id ...)))])
           (and (eq? sp space) sp-id))
         (rule-id #'rest val space))]
    [(#:only sp ...)
     (and (memq space (syntax->datum #'(sp ...))) val)]
    [(#:except sp ...)
     (and (not (memq space (syntax->datum #'(sp ...)))) val)]))

;; Whether `id` has a binding of its own in `space` (#f for the default
;; space), as opposed to the one that every space falls back to
(define (bound-in-space? id space)
  (cond
    [space
     (define in-space ((make-interned-syntax-introducer space) id 'add))
     (and (identifier-binding in-space)
          (not (free-identifier=? in-space id)))]
    [else (and (identifier-binding id) #t)]))
