;;;; src/html/entries.lisp
;;;;
;;;; The entries area (docs/site.md, "Structure and entries"): the
;;;; renderers of the dictionary entries, their parts and the four kinds
;;;; of signature, and the page kind of the dictionary entries.
;;;;
;;;; A signature reads as the sources set it (setup-document.tex, \Defun
;;;; and its kin): the operator's name, then its lambda list, then an
;;;; arrow and the values; a setf form as (setf (name lambda-list)
;;;; new-value); a type as (name syntax).  A signature of several names
;;;; is one line per name.

(in-package #:cl-ansi-spec/html)

(defparameter *entry-arrow* (string (code-char #x2192))
  "The arrow before the values of a signature, \\EV of the sources.")

(defparameter *entry-no-return-mark* (string (code-char #x25AE))
  "The bar the sources set after a signature that never returns,
\\NoReturn.")

(defun entry-line (emitter &key (class "syntax-line") body)
  "Write one line of a signature: a div of CLASS around what the
function BODY writes."
  (with-element (emitter :div :class class)
    (funcall body)))

(defun entry-lambda-list (emitter items)
  "Write ITEMS, a lambda list, new value or syntax, in a span of class
lambda-list, preceded by a space; nothing for NIL."
  (when items
    (emit-text emitter " ")
    (with-element (emitter :span :class "lambda-list")
      (render items emitter))))

(defun entry-name (emitter name)
  "Write NAME, the name of an operator, as a span of class name."
  (emit-element emitter :span '(:class "name") name))

;;; Signatures

(define-renderer :operator-signature (node emitter)
  (let ((values (node-field-value node :values))
        (operator (node-field-value node :operator)))
    (with-element (emitter :div :class "signature operator-signature"
                                :data-operator (and operator (string-downcase (symbol-name operator)))
                                :data-no-return (and (node-field-value node :no-return) "true"))
      (dolist (name (node-field-value node :names))
        (entry-line emitter
                    :body (lambda ()
                            (entry-name emitter name)
                            (entry-lambda-list emitter (node-field-value node :lambda-list))
                            (when values
                              (emit-text emitter " ")
                              (emit-element emitter :span '(:class "arrow") *entry-arrow*)
                              (emit-text emitter " ")
                              (with-element (emitter :span :class "values")
                                (render values emitter)))
                            (when (node-field-value node :no-return)
                              (emit-text emitter " ")
                              (emit-element emitter :span '(:class "no-return" :aria-hidden "true")
                                            *entry-no-return-mark*))))))))

(define-renderer :setf-signature (node emitter)
  (with-element (emitter :div :class "signature setf-signature")
    (dolist (name (node-field-value node :names))
      (entry-line emitter
                  :body (lambda ()
                          (emit-text emitter "(setf (")
                          (entry-name emitter name)
                          (entry-lambda-list emitter (node-field-value node :lambda-list))
                          (emit-text emitter ") ")
                          (with-element (emitter :span :class "new-value")
                            (render-field node :new-value emitter))
                          (emit-text emitter ")"))))))

(define-renderer :variable-signature (node emitter)
  (with-element (emitter :div :class (list "signature" "variable-signature"
                                           (and (node-field-value node :constant) "constant")))
    (entry-line emitter :body (lambda () (entry-name emitter (node-field-value node :name))))))

(define-renderer :type-signature (node emitter)
  (with-element (emitter :div :class "signature type-signature")
    (entry-line emitter
                :body (lambda ()
                        (emit-text emitter "(")
                        (entry-name emitter (node-field-value node :name))
                        (entry-lambda-list emitter (node-field-value node :syntax))
                        (emit-text emitter ")")))))

;;; Parts and entries

(define-renderer :part (node emitter)
  (with-element (emitter :section :class "part")
    (emit-element emitter :h2 '() (node-field-value node :title))
    (when (node-field-value node :none)
      (emit-element emitter :p '(:class "none") (navigation-label :none)))
    (render-field node :content emitter)))

(define-renderer :dictionary-entry (node emitter)
  (let ((attributes (placed-attributes node emitter))
        (kind (node-field-value node :entry-kind)))
    (with-element (emitter :article :class "entry" :id (getf attributes :id)
                                    :data-src (getf attributes :data-src))
      (with-element (emitter :h1)
        (loop for (name . more) on (node-field-value node :names)
              do (emit-element emitter :span '(:class "name") name)
                 (when more (emit-text emitter ", "))))
      (when kind
        (emit-element emitter :p '(:class "entry-kind") (entry-kind-label kind)))
      (render-field node :content emitter)
      (render-field node :parts emitter))))

(define-page-kind :dictionary-entry (page emitter)
  (render (page-node page) emitter)
  (structure-sibling-links page emitter))
