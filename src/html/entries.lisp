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

(defvar *entry-part-ids* nil
  "While an entry is rendered, an alist from each of its parts to the
fragment of its section, so that the rail's links reach it.")

(defun entry-part-slug (title)
  "The fragment of a part titled TITLE: \"part-\", then the words in
lower case joined by hyphens."
  (format nil "part-~{~A~^-~}"
          (loop for word in (uiop:split-string (string-downcase title) :separator " ")
                when (plusp (length word))
                  collect (remove-if-not #'alphanumericp word))))

(defun entry-part-ids (parts)
  "An alist from each of PARTS to its fragment: its title's slug, the
second part of a title with a number after it."
  (let ((seen (make-hash-table :test 'equal)))
    (loop for part in parts
          for slug = (entry-part-slug (node-field-value part :title))
          for count = (incf (gethash slug seen 0))
          collect (cons part (if (= count 1) slug (format nil "~A-~D" slug count))))))

(define-renderer :part (node emitter)
  (let ((title (node-field-value node :title)))
    (with-element (emitter :section :class (list "part" (entry-part-slug title))
                                    :id (cdr (assoc node *entry-part-ids*)))
      (emit-element emitter :h2 '() title)
      (when (node-field-value node :none)
        (emit-element emitter :p '(:class "none") (navigation-label :none)))
      (render-field node :content emitter))))

(define-renderer :dictionary-entry (node emitter)
  (let ((attributes (placed-attributes node emitter))
        (kind (node-field-value node :entry-kind))
        (*entry-part-ids* (entry-part-ids (entry-parts node))))
    (with-element (emitter :article :class "entry" :id (getf attributes :id)
                                    :data-src (getf attributes :data-src))
      (when kind
        (with-element (emitter :p :class (list "entry-kind" (format nil "kind-~(~A~)" kind)))
          (emit-element emitter :span '(:class "kind-badge") (entry-kind-label kind))))
      (with-element (emitter :h1)
        (loop for (name . more) on (node-field-value node :names)
              do (emit-element emitter :span '(:class "name") name)
                 (when more (emit-element emitter :span '(:class "name-separator") ", "))))
      (render-field node :content emitter)
      (render-field node :parts emitter))))

;;; The rail of an entry

(defun entry-parts (node)
  "The parts of the entry NODE, as nodes."
  (remove-if-not (lambda (part) (and (typep part 'node) (eq (node-kind part) :part)))
                 (node-field-value node :parts)))

(defun entry-issue-names (node)
  "The names of the issues marked in the entry NODE, each once, in order."
  (let ((names '()))
    (model:walk-nodes (lambda (inner)
                        (when (eq (node-kind inner) :issue-start)
                          (pushnew (node-field-value inner :name) names :test #'string=)))
                      node)
    (nreverse names)))

(defun entry-rail (page emitter)
  "Write the rail of the entry PAGE: links to its parts, then the entry's
source and the issues marked in it."
  (let* ((node (page-node page))
         (ids (entry-part-ids (entry-parts node)))
         (issues (entry-issue-names node))
         (source (render-span-text node)))
    (when ids
      (emit-element emitter :p '(:class "rail-heading") (navigation-label :on-this-page))
      (structure-rail-links (loop for (part . id) in ids
                                  collect (cons (format nil "#~A" id)
                                                (node-field-value part :title)))
                            emitter))
    (emit-element emitter :p '(:class "rail-heading") (navigation-label :this-entry))
    (with-element (emitter :ul :class "rail-facts")
      (when source
        (with-element (emitter :li :class "rail-source")
          (emit-text emitter (format nil "~A " (navigation-label :source)))
          (emit-element emitter :code '() source)))
      (dolist (issue issues)
        (with-element (emitter :li :class "rail-issue")
          (emit-text emitter (format nil "~A " (navigation-label :issue)))
          (emit-element emitter :code '() issue))))))

(define-page-kind :dictionary-entry (page emitter)
  (with-doc-layout (emitter :sidebar (structure-sidebar page emitter)
                            :rail (entry-rail page emitter))
    (structure-breadcrumbs page emitter)
    (render (page-node page) emitter)
    (structure-sibling-links page emitter)))
