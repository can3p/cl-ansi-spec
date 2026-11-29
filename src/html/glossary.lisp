;;;; src/html/glossary.lisp
;;;;
;;;; The glossary area (docs/site.md, "Glossary"): the renderers of the
;;;; glossary groups, entries, senses, examples and stress marks, and the
;;;; page kinds of the group pages (glossary/<letter>.html) and of
;;;; glossary/index.html.

(in-package #:cl-ansi-spec/html)

;;; The words of the notation, as the sources set them
;;; (src/model/build-glossary.lisp, *part-of-speech-texts*, *usage-texts*).

(defparameter *glossary-part-of-speech-labels*
  '((:noun . "n.") (:verb . "v.") (:transitive-verb . "v.t.")
    (:adjective . "adj.") (:adverb . "adv."))
  "The text the sources set for each part of speech.")

(defparameter *glossary-usage-labels*
  '((:ansi . "ANSI") (:ieee . "IEEE") (:iso . "ISO") (:traditional . "Trad.")
    (:mathematics . "Math.") (:idiomatic . "Idiom.") (:computers . "Comp."))
  "The text the sources set for each usage.")

(defparameter *glossary-stress-marks*
  '((:primary . "ˈ") (:secondary . "ˌ") (:optional . "ˈˌ"))
  "The IPA mark written for each level of stress.")

(defun glossary-label (alist key)
  "The label of KEY in ALIST."
  (or (cdr (assoc key alist)) (site-fail "No glossary label for ~S." key)))

(defun glossary-kind-class (key)
  "A class name for the enum value KEY."
  (string-downcase (symbol-name key)))

;;; Notation

(defun glossary-emit-tags (emitter keys alist class)
  "Write each of KEYS as a span of CLASS labelled from ALIST."
  (dolist (key keys)
    (emit-element emitter :span (list :class (list class (glossary-kind-class key)))
                  (glossary-label alist key))
    (emit-text emitter " ")))

(defun glossary-emit-notation (emitter node)
  "Write the parts of speech and usages of NODE, an entry or a sense."
  (glossary-emit-tags emitter (node-field-value node :parts-of-speech)
                      *glossary-part-of-speech-labels* "part-of-speech")
  (glossary-emit-tags emitter (node-field-value node :usages)
                      *glossary-usage-labels* "usage"))

(define-renderer :stress (node emitter)
  (let ((level (node-field-value node :level)))
    (emit-element emitter :span (list :class (list "stress" (glossary-kind-class level)))
                  (glossary-label *glossary-stress-marks* level))))

(define-renderer :glossary-example (node emitter)
  (with-element (emitter :span :class "glossary-example")
    (render-field node :content emitter)))

;;; Senses and entries

(define-renderer :glossary-sense (node emitter)
  (with-element (emitter :div :class "sense")
    (with-element (emitter :p :class "definition")
      (glossary-emit-notation emitter node)
      (render-field node :content emitter))
    (dolist (example (node-field-value node :examples))
      (with-element (emitter :p :class "example")
        (render example emitter)))
    (render-field node :figures emitter)))

(defun glossary-render-senses (emitter senses)
  "Write SENSES: the numbered ones in an ordered list, a sense without a
number as a block of its own."
  (loop while senses
        do (if (node-field-value (first senses) :number)
               (with-element (emitter :ol :class "senses")
                 (loop while (and senses (node-field-value (first senses) :number))
                       do (let ((sense (pop senses)))
                            (with-element (emitter :li :value (node-field-value sense :number))
                              (render sense emitter)))))
               (render (pop senses) emitter))))

(define-renderer :glossary-entry (node emitter)
  (let ((attributes (placed-attributes node emitter)))
    ;; WITH-ELEMENT takes literal attribute pairs, not the plist PLACED-ATTRIBUTES gives.
    (emit-open emitter :article (list* :class "glossary-entry" attributes))
    (with-element (emitter :h2 :class "term")
      (emit-element emitter :dfn '() (node-field-value node :term)))
    (let ((pronunciation (node-field-value node :pronunciation)))
      (when (or pronunciation (node-field-value node :parts-of-speech)
                (node-field-value node :usages))
        (with-element (emitter :p :class "notation")
          (when pronunciation
            (with-element (emitter :span :class "pronunciation")
              (render pronunciation emitter))
            (emit-text emitter " "))
          (glossary-emit-notation emitter node))))
    (glossary-render-senses emitter (node-field-value node :senses))
    (emit-close emitter :article)))

;;; Groups

(defun glossary-group-letter (node)
  "The letter heading of the group NODE."
  (node-field-value node :letter))

(define-renderer :glossary-group (node emitter)
  (with-element (emitter :div :class "glossary-group" :data-letter (glossary-group-letter node))
    (render-field node :entries emitter)))

(define-page-kind :glossary-group (page emitter)
  (let ((node (page-node page)))
    (with-element (emitter :article :class "glossary-page")
      (emit-element emitter :h1 '() (page-title page))
      (render node emitter))))

;;; glossary/index.html

(defun glossary-group-entries (group)
  "The glossary entries of GROUP."
  (remove-if-not (lambda (item) (and (typep item 'node) (eq (node-kind item) :glossary-entry)))
                 (node-field-value group :entries)))

(define-page-kind :glossary-index (page emitter)
  (with-element (emitter :article :class "glossary-index")
      (emit-element emitter :h1 '() (page-title page))
      (with-element (emitter :nav :class "letters")
        (with-element (emitter :ul)
          (dolist (group-page (page-items page))
            (with-element (emitter :li)
              (emit-element emitter :a (list :href (href-to group-page page))
                            (glossary-group-letter (page-node group-page)))))))
      (dolist (group-page (page-items page))
        (let ((group (page-node group-page)))
          (with-element (emitter :section :class "glossary-letter")
            (with-element (emitter :h2)
              (emit-element emitter :a (list :href (href-to group-page page))
                            (glossary-group-letter group)))
            (with-element (emitter :ul :class "terms")
              (dolist (entry (glossary-group-entries group))
                (with-element (emitter :li)
                  (emit-element emitter :a (list :href (href-to entry page))
                                (node-field-value entry :term))))))))))
