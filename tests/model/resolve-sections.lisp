;;;; tests/model/resolve-sections.lisp
;;;;
;;;; Tests of section and figure references.

(in-package #:cl-ansi-spec/tests)

(define-test resolve-sections
  :parent model
  :description "Section, chapter and figure references, the table of
contents and the list of figures.")

(defun secref-fixture ()
  "A small model: chapter ChapOne holding sections A (with subsection B)
and a figure F, and a chapter ChapTwo; references to each, to a missing
label and to a label two nodes share."
  (flet ((ref (kind label) (model:make-node kind :label label))
         (section (id number level &rest children)
           (model:make-node :section :id id :number number :level level
                                     :title (list id) :children children)))
    (list (model:make-node
           :chapter :id "ChapOne" :number "1" :title '("One")
           :children
           (list (section "A" "1.1" 1
                          (model:make-node :paragraph
                                           :content (list (ref :section-ref "\\B")
                                                          (ref :figure-ref "\\F")
                                                          (ref :section-ref "\\ChapTwo")
                                                          (ref :section-ref "\\Missing")
                                                          (ref :figure-ref "\\A")
                                                          (ref :section-ref "\\Dup")))
                          (section "B" "1.1.1" 2))
                 (model:make-node :figure :id "F" :number "1-1" :caption '("Fig")
                                          :content (list (model:make-node :paragraph :content '("x"))))
                 (section "Dup" "1.2" 1)))
          (model:make-node :chapter :id "ChapTwo" :number "2" :title '("Two")
                           :children (list (section "Dup" "2.1" 1))))))

(defun secref-refs (model)
  "The reference nodes of MODEL, in order."
  (let ((found '()))
    (model:walk-nodes (lambda (node)
                        (when (member (model:node-kind node) '(:section-ref :figure-ref))
                          (push node found)))
                      model)
    (nreverse found)))

(defun secref-target (node)
  (let ((target (model:node-field-value node :target)))
    (and target (list (model:target-kind target) (model:target-id target)))))

(define-test resolve-sections-lookup
  :parent resolve-sections
  (let* ((model (secref-fixture))
         (problems (model:resolve-section-references model))
         (targets (mapcar #'secref-target (secref-refs model))))
    (is equal '((:section "B") (:figure "F") (:chapter "ChapTwo") nil nil nil) targets)
    (is equal '(:unresolved-reference :unresolved-reference :unresolved-reference)
        (mapcar #'model:problem-kind problems))
    (true (search "No chapter or section has the label \"Missing\"" (model:problem-message (first problems))))
    (true (search "No figure has the label \"A\"" (model:problem-message (second problems))))
    (true (search "ambiguous" (model:problem-message (third problems))))))

(define-test resolve-sections-aliases
  :parent resolve-sections
  ;; A reference by another label of a chapter or section finds the node,
  ;; and its target names the node's id.
  (let* ((ref (model:make-node :section-ref :label "\\Short"))
         (other (model:make-node :section-ref :label "\\Old"))
         (model (list (model:make-node :chapter :id "ChapOne" :aliases '("Short") :number "1"
                                                :title '("One")
                                                :children (list (model:make-node
                                                                 :section :id "New" :aliases '("Old")
                                                                 :number "1.1" :level 1 :title '("S")
                                                                 :children (list ref other)))))))
    (is equal '() (model:resolve-section-references model))
    (is equal '(:chapter "ChapOne") (secref-target ref))
    (is equal '(:section "New") (secref-target other))))

(define-test resolve-sections-alias-ambiguity
  :parent resolve-sections
  ;; A node named by its id and an alias is one candidate; two nodes
  ;; named by one label are ambiguous.
  (flet ((section (id aliases number)
           (model:make-node :section :id id :aliases aliases :number number :level 1
                                     :title '("S"))))
    (let* ((one (model:make-node :section-ref :label "\\X"))
           (two (model:make-node :section-ref :label "\\Y"))
           (model (list (model:make-node :chapter :id "C" :number "1" :title '("C")
                                                  :children (list one two (section "X" '("X") "1.1")
                                                                  (section "Y" '() "1.2")
                                                                  (section "Z" '("Y") "1.3"))))))
      (is = 1 (length (model:resolve-section-references model)))
      (is equal '(:section "X") (secref-target one))
      (false (secref-target two)))))

(define-test resolve-sections-positions
  :parent resolve-sections
  ;; \\thissection names the innermost section, \\thenextfigure the first
  ;; figure after it in its chapter; with none they are reported.
  (flet ((make (kind) (model:make-node kind))
         (section (id &rest children)
           (model:make-node :section :id id :number "1.1" :level 1 :title '("S")
                                     :children children)))
    (let* ((this (make :this-section)) (inner (make :this-section))
           (next (make :next-figure)) (late (make :next-figure)) (lost (make :next-figure))
           (model (list (model:make-node
                         :chapter :id "C1" :number "1" :title '("C")
                         :children
                         (list (section "A" (model:make-node :paragraph :content (list this next))
                                        (section "B" (model:make-node :paragraph :content (list inner))))
                               (model:make-node :figure :id "F1" :number "1-1" :caption '("x") :content '())
                               (section "C" (model:make-node :paragraph :content (list late)))
                               (model:make-node :figure :id "F2" :number "1-2" :caption '("x") :content '())))
                        (model:make-node :chapter :id "C2" :number "2" :title '("C")
                                         :children (list (section "D" (model:make-node :paragraph :content (list lost))))))))
      (let ((problems (model:resolve-section-references model)))
        (is equal '(:section "A") (secref-target this))
        (is equal '(:section "B") (secref-target inner))
        (is equal '(:figure "F1") (secref-target next))
        (is equal '(:figure "F2") (secref-target late))
        (false (secref-target lost))
        (is = 1 (length problems))
        (true (search "No figure follows" (model:problem-message (first problems))))))))

(define-test resolve-sections-label-forms
  :parent resolve-sections
  (is equal "Abc" (model::secref-label-id "\\Abc"))
  (is equal "Abc" (model::secref-label-id " \\Abc "))
  (is equal "Abc" (model::secref-label-id "Abc"))
  (is eq nil (model::secref-label-id "\\"))
  (is eq nil (model::secref-label-id "")))

(define-test resolve-sections-toc
  :parent resolve-sections
  (let ((toc (model:table-of-contents (secref-fixture))))
    (is equal '("ChapOne" "ChapTwo") (mapcar #'model:secref-toc-entry-id toc))
    (is equal '("A" "Dup") (mapcar #'model:secref-toc-entry-id
                                   (model:secref-toc-entry-children (first toc))))
    (is equal '("B") (mapcar #'model:secref-toc-entry-id
                             (model:secref-toc-entry-children
                              (first (model:secref-toc-entry-children (first toc))))))
    (is equal "1.1.1" (model:secref-toc-entry-number
                       (first (model:secref-toc-entry-children
                               (first (model:secref-toc-entry-children (first toc)))))))))

(define-test resolve-sections-figures
  :parent resolve-sections
  (let ((figures (model:list-of-figures (secref-fixture))))
    (is = 1 (length figures))
    (is equal '("F" "1-1" ("Fig") "ChapOne")
        (let ((figure (first figures)))
          (list (model:secref-figure-entry-id figure) (model:secref-figure-entry-number figure)
                (model:secref-figure-entry-caption figure) (model:secref-figure-entry-chapter figure))))))

;;; The whole spec

(defparameter *secref-unresolved*
  '(("ConstituentTraitsOfStdChars" 3
     "a figure whose \\DefineFigure is commented out in the source (concept-syntax.tex:386)"))
  "The labels of the whole spec's references that resolve to nothing:
(label count reason).  The chapters' short names and the sections' other
labels resolve through the :ALIASES of their nodes.")

(defvar *secref-whole* nil
  "The problems of resolving the whole spec's references, once per run.")

(defun secref-whole-problems ()
  (or *secref-whole*
      (setf *secref-whole* (model:resolve-section-references (whole-spec-nodes)))))

(defun secref-problem-label (problem)
  "The label a problem of the form `... has the label \"X\".' names."
  (let* ((message (model:problem-message problem))
         (open (position #\" message))
         (start (and open (1+ open))))
    (and start (subseq message start (position #\" message :start start)))))

(define-test resolve-sections-whole-spec
  :parent resolve-sections
  (let* ((problems (secref-whole-problems))
         (labels (remove nil (mapcar #'secref-problem-label problems))))
    (is equal (sort (copy-list (mapcar #'first *secref-unresolved*)) #'string<)
        (sort (remove-duplicates labels :test #'string=) #'string<))
    (loop for (label count) in *secref-unresolved*
          do (is = count (count label labels :test #'string=)))
    (true (every (lambda (problem) (eq :unresolved-reference (model:problem-kind problem))) problems))))

(define-test resolve-sections-whole-spec-resolved
  :parent resolve-sections
  (secref-whole-problems)
  ;; The words `this section' and `the next figure' all resolve.
  (dolist (kind '(:this-section :next-figure))
    (let ((nodes (whole-spec-all kind)))
      (true (plusp (length nodes)))
      (true (every #'secref-target nodes))))
  (let ((refs (append (whole-spec-all :section-ref) (whole-spec-all :figure-ref))))
    (true (> (count-if #'secref-target refs) 100))
    (is = (length (secref-whole-problems)) (count-if-not #'secref-target refs))
    ;; Every figure of the spec is in the list, once.
    (let ((figures (model:list-of-figures (whole-spec-nodes))))
      (is = (length figures) (length (whole-spec-all :figure))))))
