;;;; tests/html/blocks.lisp
;;;;
;;;; Tests of the renderers of the blocks, tables and BNF areas
;;;; (src/html/blocks.lisp, tables.lisp, bnf.lisp): exact markup on
;;;; hand-made nodes, and real nodes built from lines of the spec.

(in-package #:cl-ansi-spec/tests)

(define-test blocks
  :parent html
  :description "The renderers of paragraphs, code, lists, notes, tables, figures and BNF.")

(defun blocks-test-node (kind &rest initargs)
  (apply #'pages-test-node kind initargs))

(defun blocks-test-html (node &optional (report (html:make-site-report)))
  "What rendering NODE writes on a chapter page, and the kinds of the
problems it noted."
  (let ((out (render-test-string node (lambda (e) (html:render node e)) report)))
    (values out (mapcar #'html:site-problem-kind (html:site-report-problems report)))))

(define-test blocks-paragraph
  :parent blocks
  (multiple-value-bind (out problems)
      (blocks-test-html (blocks-test-node :paragraph :content '("a < b")))
    (is string= (format nil "<p>a &lt; b</p>~%") out)
    (is equal '() problems)))

(define-test blocks-code-block
  :parent blocks
  :description "The lines exactly: blank lines and leading spaces kept, no
newline after the last line, no line break the emitter adds inside the pre."
  (is string= (format nil "<pre class=\"code-block\"><code> <span class=\"tok-paren\">(</span>let ~
<span class=\"tok-paren\">((</span>x <span class=\"tok-number\">1</span><span class=\"tok-paren\">))</span>~%~%   x &amp; y</code></pre>~%")
      (blocks-test-html
       (blocks-test-node :code-block
                         :lines (list (blocks-test-node :code-line :content '(" (let ((x 1))"))
                                      (blocks-test-node :code-line)
                                      (blocks-test-node :code-line :content '("   x & y")))))))

(define-test blocks-item-list
  :parent blocks
  :description "Items with and without a label; what stands between items
goes into an li of its own, nothing is dropped."
  (multiple-value-bind (out problems)
      (blocks-test-html
       (blocks-test-node
        :item-list
        :items (list (blocks-test-node :item :label '("a.")
                                             :content (list (blocks-test-node :paragraph :content '("one"))))
                     (blocks-test-node :editor-note :content '("n") :hidden t)
                     (blocks-test-node :item
                                       :content (list (blocks-test-node :paragraph :content '("two")))))))
    (is string= (format nil "<ul class=\"item-list\"><li class=\"item\"><span class=\"item-label\">a.</span>~
                             <div class=\"item-body\"><p>one</p>~%</div>~%</li>~%~
                             <li class=\"list-anchor\"><details class=\"note editor-note\">~
                             <summary>Editor's note</summary>~%<p>n</p>~%</details>~%</li>~%~
                             <li class=\"item\"><div class=\"item-body\"><p>two</p>~%</div>~%</li>~%</ul>~%")
        out)
    (is equal '() problems)))

(define-test blocks-notes
  :parent blocks
  :description "A hidden note is a closed details, a shown one an open
details; inside a paragraph, where a details may not stand, a span."
  (is string= (format nil "<details class=\"note reviewer-note\"><summary>Reviewer's note</summary>~%~
                           <p>r</p>~%</details>~%")
      (blocks-test-html (blocks-test-node :reviewer-note :content '("r") :hidden t)))
  (is string= (format nil "<details class=\"note editor-note\" open><summary>Editor's note</summary>~%~
                           <p>e</p>~%</details>~%")
      (blocks-test-html (blocks-test-node :editor-note :content '("e"))))
  (is string= (format nil "<p>x <span class=\"note reviewer-note\" data-hidden=\"true\">~
                           <span class=\"note-label\">Reviewer's note</span> r</span></p>~%")
      (blocks-test-html (blocks-test-node :paragraph
                                          :content (list "x " (blocks-test-node :reviewer-note
                                                                                :content '("r")
                                                                                :hidden t))))))

;;; Real nodes

(defvar *blocks-test-fixtures* nil
  "The nodes of the spec lines the tests render, built once.")

(defun blocks-test-fixture (name job file first last)
  "The nodes built from FILE's lines FIRST to LAST of JOB, cached under NAME."
  (or (cdr (assoc name *blocks-test-fixtures*))
      (let ((nodes (model:build-fixture job :file file :lines (list first last))))
        (push (cons name nodes) *blocks-test-fixtures*)
        nodes)))

(defun blocks-test-unrendered-kinds (html)
  "The data-kind of every unrendered element in HTML, as keywords."
  (loop with start = 0
        for at = (search "class=\"unrendered\"" html :start2 start)
        while at
        collect (let* ((k (search "data-kind=\"" html :start2 at))
                       (from (+ k 11)))
                  (intern (string-upcase (subseq html from (position #\" html :start from))) :keyword))
        do (setf start (1+ at))))

(define-test blocks-spec-nodes
  :parent blocks
  :description "A BNF rule, a code block, an item list and a figure, built from the spec, render with no renderer of these areas missing."
  (unwind-protect
       (let ((report (html:make-site-report))
             (kinds '()))
         (flet ((check (name job file first last kind)
                  (let* ((nodes (blocks-test-fixture name job file first last))
                         (node (find kind nodes :key #'model:node-kind)))
                    (true node "No ~S in ~A lines ~D-~D." kind file first last)
                    (when node
                      (let ((out (blocks-test-html node report)))
                        (setf kinds (append (blocks-test-unrendered-kinds out) kinds)))))))
           (check :bnf "chap-3" "concept-bvl.tex" 88 100 :bnf-rule)
           (check :code "chap-2" "concept-syntax.tex" 550 560 :code-block)
           (check :list "chap-3" "concept-bvl.tex" 495 520 :item-list)
           (check :figure "chap-2" "concept-syntax.tex" 105 200 :figure))
         (is equal '()
             (intersection kinds '(:paragraph :code-block :code-line :item-list :item :table :row
                                   :cell :figure :bnf-rule :bnf-break :bnf-optional :bnf-zero-or-more
                                   :bnf-one-or-more :bnf-group :bnf-parenthesized :bnf-bracketed
                                   :angle-name :editor-note :reviewer-note :bnf-repeat-previous :bnf-required
                                   :bnf-indirection :bnf-caret :bnf-interleave))
             "Unrendered kinds of the area."))
    (setf *blocks-test-fixtures* nil)
    (model:forget-job-runs)))
