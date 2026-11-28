;;;; src/html/inlines.lisp
;;;;
;;;; The renderers of the inlines area:
;;;; parameters, code, emphasis, the notation of examples, citations, issue
;;;; and index anchors, and every reference through HREF-TO
;;;; (docs/site.md, "Inlines").

(in-package #:cl-ansi-spec/html)

;;; Fonts by meaning

(defun inline-name-element (emitter tag class name)
  "Write a TAG element of CLASS holding the text NAME."
  (emit-element emitter tag (list :class class) name))

(define-renderer :param (node emitter)
  (inline-name-element emitter :var "param" (node-field-value node :name)))

(define-renderer :format-directive (node emitter)
  (with-element (emitter :code :class "format-directive")
    (emit-text emitter (concatenate 'string "~" (node-field-value node :name)))))

(define-renderer :lambda-list-keyword (node emitter)
  (inline-name-element emitter :code "lambda-list-keyword" (node-field-value node :name)))

(define-renderer :metavariable (node emitter)
  ;; The sources set the name in italic between double angle brackets.
  (with-element (emitter :span :class "metavariable")
    (emit-text emitter "⟪")
    (emit-element emitter :i '() (node-field-value node :name))
    (emit-text emitter "⟫")))

(defun inline-wrap (node emitter tag &optional class)
  "Write NODE's :CONTENT inside a TAG element, of CLASS when given."
  (with-element (emitter tag :class class)
    (render-field node :content emitter)))

(define-renderer :code (node emitter) (inline-wrap node emitter :code))
(define-renderer :emphasis (node emitter) (inline-wrap node emitter :em))
(define-renderer :strong (node emitter) (inline-wrap node emitter :strong))
(define-renderer :citation (node emitter) (inline-wrap node emitter :cite "citation"))
(define-renderer :input (node emitter) (inline-wrap node emitter :span "input"))

;;; The notation of examples

(defun inline-arrow (emitter class glyph &optional above)
  "Write an example's sign of CLASS: GLYPH, with the word ABOVE set over
it when the sources do (\\OV, \\NV)."
  (with-element (emitter :span :class (list "arrow" class))
    (when above
      (emit-element emitter :span '(:class "above") above))
    (emit-text emitter glyph)))

(define-renderer :evaluates-to (node emitter)
  (declare (ignore node))
  (inline-arrow emitter "evaluates-to" "→"))

(define-renderer :may-evaluate-to (node emitter)
  (declare (ignore node))
  (inline-arrow emitter "may-evaluate-to" "→" "or"))

(define-renderer :does-not-evaluate-to (node emitter)
  (declare (ignore node))
  (inline-arrow emitter "does-not-evaluate-to" "→" "not"))

(define-renderer :equivalent (node emitter)
  (declare (ignore node))
  (inline-arrow emitter "equivalent" "≡"))

(define-renderer :output (node emitter)
  (declare (ignore node))
  (inline-arrow emitter "output" "▷"))

;;; Anchors

(define-renderer :index-entry (node emitter)
  ;; An empty anchor the index pages link to; its id is the node's fragment.
  (emit-element emitter :a (list* :class "index-anchor" (placed-attributes node emitter))))

(defun inline-issue-marker (node emitter class title-key text)
  "Write the mark of an issue: a span of CLASS carrying the issue's name
as data-issue and, as its title, the words of TITLE-KEY about it; its
text is TEXT, or the label \"issue\" and the name when TEXT is NIL."
  (let ((name (node-field-value node :name)))
    (emit-element emitter :span
                  (list :class (list "issue-marker" class)
                        :data-issue name
                        :title (format nil (navigation-label title-key) name))
                  (or text (format nil "~A ~A" (navigation-label :issue) name)))))

(define-renderer :issue-start (node emitter)
  (inline-issue-marker node emitter "issue-start" :issue-starts nil))

(define-renderer :issue-end (node emitter)
  (inline-issue-marker node emitter "issue-end" :issue-ends "▸"))

;;; References

(defun inline-reference (node emitter target classes text-fn)
  "Write the reference NODE to TARGET: a link of CLASSES (a list of
strings) holding what TEXT-FN writes when TARGET resolves to a place;
else a span of CLASSES and \"unresolved\" holding the same, carrying the
fragment NOTE-SITE-PROBLEM gives it."
  (let ((href (and target (href-to target (emitter-page emitter)))))
    (if href
        (with-element (emitter :a :class classes :href href)
          (funcall text-fn))
        (let ((fragment (note-site-problem
                         emitter :unresolved-reference node
                         (format nil "Unresolved ~(~A~)~@[ ~A~]."
                                 (node-kind node) (inline-reference-text node)))))
          (with-element (emitter :span :class (append classes '("unresolved")) :id fragment)
            (funcall text-fn))))))

(defun inline-reference-text (node)
  "What NODE, a reference, names: its text or label."
  (some (lambda (name)
          (let ((field (find-field (node-kind node) name)))
            (and field (node-field-value node field))))
        '(:text :label)))

(define-renderer :term-ref (node emitter)
  (let ((text (node-field-value node :text)))
    (inline-reference node emitter (node-field-value node :target)
                      '("term-ref")
                      (lambda ()
                        (if (node-field-value node :defining)
                            (emit-element emitter :dfn '() text)
                            (emit-text emitter text))))))

(defun inline-entryless-p (node)
  "True when the :OPERATOR-REF NODE can name no entry by the model's rule
(a keyword, a package, a lambda list or loop keyword): no target is
expected, so none is a defect."
  (eq (model:clref-resolve (node-field-value node :via) (node-field-value node :text)
                           (load-time-value (make-hash-table :test 'equal) t))
      :entryless))

(define-renderer :operator-ref (node emitter)
  (let ((text (node-field-value node :text))
        (classes (list "operator-ref" (format nil "via-~(~A~)" (node-field-value node :via)))))
    (if (and (null (node-field-value node :target)) (inline-entryless-p node))
        (with-element (emitter :span :class classes)
          (emit-element emitter :code '() text))
        (inline-reference node emitter (node-field-value node :target) classes
                          (lambda () (emit-element emitter :code '() text))))))

(defun inline-target-node (emitter target)
  "The node of EMITTER's page map TARGET points to, or NIL."
  (and target (target-node target (page-map (emitter-page emitter)))))

(defun inline-number-text (node)
  "The number a section, chapter or figure shows, or NIL."
  (let ((field (find-field (node-kind node) :number)))
    (and field (node-field-value node field))))

(defun inline-numbered-text (emitter target word)
  "WORD and the number of the node TARGET points to (\"Section 3.4\"); the
node's id when it has no number; NIL when TARGET points to no node."
  (let ((node (inline-target-node emitter target)))
    (and node
         (let ((number (inline-number-text node)))
           (if number
               (format nil "~A ~A" word number)
               (format nil "~A" (node-field-value node :id)))))))

(defun inline-numbered-reference (node emitter word)
  "A reference to a section, chapter or figure: WORD and its number as
the link text; the label as written when it does not resolve."
  (let* ((target (node-field-value node :target))
         (label (node-field-value node :label))
         (text (or (inline-numbered-text emitter target word) label)))
    (inline-reference node emitter target (list (string-downcase (symbol-name (node-kind node))))
                      (lambda () (emit-text emitter text)))))

(define-renderer :section-ref (node emitter) (inline-numbered-reference node emitter "Section"))
(define-renderer :figure-ref (node emitter) (inline-numbered-reference node emitter "Figure"))

(define-renderer :this-section (node emitter)
  (inline-reference node emitter (node-field-value node :target) '("this-section")
                    (lambda () (emit-text emitter "this section"))))

(define-renderer :next-figure (node emitter)
  (let ((target (node-field-value node :target)))
    (inline-reference node emitter target '("next-figure")
                      (lambda ()
                        (emit-text emitter (or (inline-numbered-text emitter target "Figure")
                                               "the next figure"))))))
