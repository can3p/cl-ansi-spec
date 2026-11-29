;;;; tests/html/inlines.lisp
;;;;
;;;; Tests of the inline and reference renderers (src/html/inlines.lisp), on
;;;; the page-map test document of pages.lisp: markup of each kind, links
;;;; through HREF-TO, unresolved references as noted spans.

(in-package #:cl-ansi-spec/tests)

(define-test inlines
  :parent html
  :description "The renderers of the inlines area.")

(defun inlines-test-render (items &key (page-path "chapters/_43hap_4Fne.html"))
  "What rendering ITEMS on the page at PAGE-PATH of the test document
writes, and the site report's problems."
  (let* ((document (pages-test-document))
         (map (html:build-page-map document))
         (report (html:make-site-report))
         (text (with-output-to-string (stream)
                 (let ((emitter (html:make-emitter stream page-path
                                                   :page (html:page-at map page-path)
                                                   :report report)))
                   (html:render items emitter)))))
    (values text (html:site-report-problems report))))

(defun inlines-node (kind &rest initargs)
  (apply #'pages-test-node kind initargs))

(define-test inlines-fonts
  :parent inlines
  (flet ((out (node) (values (inlines-test-render node))))
    (is string= "<var class=\"param\">item1</var>" (out (inlines-node :param :name "item1")))
    (is string= "<code class=\"format-directive\">~:@T</code>"
        (out (inlines-node :format-directive :name ":@T")))
    (is string= "<code class=\"lambda-list-keyword\">&amp;optional</code>"
        (out (inlines-node :lambda-list-keyword :name "&optional")))
    (is string= "<span class=\"metavariable\">⟪<i>var</i>⟫</span>"
        (out (inlines-node :metavariable :name "var")))
    (is string= "<code>(a &lt; <var class=\"param\">x</var>)</code>"
        (out (inlines-node :code :content (list "(a < " (inlines-node :param :name "x") ")"))))
    (is string= "<em>true</em>" (out (inlines-node :emphasis :content '("true"))))
    (is string= "<strong>Examples:</strong>" (out (inlines-node :strong :content '("Examples:"))))
    (is string= "<cite class=\"citation\">CLtL</cite>"
        (out (inlines-node :citation :content '("CLtL"))))
    (is string= "<span class=\"input\">(read)</span>"
        (out (inlines-node :input :content '("(read)"))))))

(define-test inlines-notation
  :parent inlines
  (flet ((out (kind) (values (inlines-test-render (inlines-node kind)))))
    (is string= "<span class=\"arrow evaluates-to\">→</span>" (out :evaluates-to))
    (is string= "<span class=\"arrow may-evaluate-to\"><span class=\"above\">or</span>→</span>"
        (out :may-evaluate-to))
    (is string= "<span class=\"arrow does-not-evaluate-to\"><span class=\"above\">not</span>→</span>"
        (out :does-not-evaluate-to))
    (is string= "<span class=\"arrow equivalent\">≡</span>" (out :equivalent))
    (is string= "<span class=\"arrow output\">▷</span>" (out :output))))

(define-test inlines-anchors
  :parent inlines
  (let* ((document (pages-test-document))
         (map (html:build-page-map document))
         (page (html:page-at map "sections/_53cope.html"))
         (entry (pages-test-find document :index-entry 0))
         (second (pages-test-find document :index-entry 1))
         (out (with-output-to-string (stream)
                (let ((emitter (html:make-emitter stream (html:page-path page) :page page
                                                  :report (html:make-site-report))))
                  (html:render (list entry second) emitter)))))
    (is string= (format nil "<a class=\"index-anchor\" id=\"idx-car\"></a>~
                             <a class=\"index-anchor\" id=\"idx-car~~2\"></a>")
        (remove #\Newline out)))
  (is string= "<span class=\"issue-marker issue-start\" data-issue=\"X:Y\" title=\"The text marked as issue X:Y starts here\">issue X:Y</span>"
      (values (inlines-test-render (inlines-node :issue-start :name "X:Y"))))
  (is string= "<span class=\"issue-marker issue-end\" data-issue=\"X:Y\" title=\"The text marked as issue X:Y ends here\">▸</span>"
      (values (inlines-test-render (inlines-node :issue-end :name "X:Y")))))

(define-test inlines-references
  :parent inlines
  (flet ((target (kind id) (model:make-target kind id))
         (out (node) (values (inlines-test-render node))))
    (is string= "<a class=\"term-ref\" href=\"../glossary/c.html#g-car\">cars</a>"
        (out (inlines-node :term-ref :text "cars" :target (target :glossary "car"))))
    (is string= "<a class=\"term-ref\" href=\"../glossary/c.html#g-car\"><dfn>car</dfn></a>"
        (out (inlines-node :term-ref :text "car" :defining t :target (target :glossary "car"))))
    (is string= "<a class=\"operator-ref via-function\" href=\"../entries/car.html\"><code>car</code></a>"
        (out (inlines-node :operator-ref :text "car" :via :function :target (target :entry "car"))))
    (is string= "<a class=\"section-ref\" href=\"../sections/_53cope.html\">Section 1.1</a>"
        (out (inlines-node :section-ref :label "Scope" :target (target :section "Scope"))))
    (is string= "<a class=\"section-ref\" href=\"_43hap_4Fne.html\">Section 1</a>"
        (out (inlines-node :section-ref :label "ChapOne" :target (target :chapter "ChapOne"))))
    (is string= "<a class=\"this-section\" href=\"../sections/_53cope.html\">this section</a>"
        (out (inlines-node :this-section :target (target :section "Scope"))))
    (is string= "<a class=\"figure-ref\" href=\"../sections/_53cope.html#fig-_46ig_41\">Figure 1-1</a>"
        (out (inlines-node :figure-ref :label "FigA" :target (target :figure "FigA"))))
    (is string= "<a class=\"next-figure\" href=\"../sections/_53cope.html#fig-_46ig_41\">Figure 1-1</a>"
        (out (inlines-node :next-figure :target (target :figure "FigA"))))))

(define-test inlines-unresolved
  :parent inlines
  (multiple-value-bind (text problems)
      (inlines-test-render
       (list (inlines-node :term-ref :text "dotted lists")
             " "
             (inlines-node :section-ref :label "Missing")
             " "
             (inlines-node :operator-ref :text "nope" :via :macro
                           :target (model:make-target :entry "no-such-entry"))))
    (is string= (format nil "<span class=\"term-ref unresolved\" id=\"defect-1\">dotted lists</span> ~
                 <span class=\"section-ref unresolved\" id=\"defect-2\">Missing</span> ~
                 <span class=\"operator-ref via-macro unresolved\" id=\"defect-3\"><code>nope</code></span>")
        (substitute-if #\Space (lambda (c) (char= c #\Newline)) text))
    (is equal '(:unresolved-reference :unresolved-reference :unresolved-reference)
        (mapcar #'html:site-problem-kind problems))
    (is equal '("defect-1" "defect-2" "defect-3") (mapcar #'html:site-problem-fragment problems))
    (is string= "Unresolved term-ref dotted lists." (html:site-problem-message (first problems)))))

(define-test inlines-entryless
  :parent inlines
  ;; A reference that by the model's rule names no entry (a keyword, a
  ;; lambda list keyword) has no target and is no defect.
  (multiple-value-bind (text problems)
      (inlines-test-render
       (list (inlines-node :operator-ref :text ":test" :via :any)
             (inlines-node :operator-ref :text "\\&rest" :via :lambda-list-keyword)))
    (is string= (format nil "<span class=\"operator-ref via-any\"><code>:test</code></span>~
                 <span class=\"operator-ref via-lambda-list-keyword\"><code>\\&amp;rest</code></span>")
        (remove #\Newline text))
    (is equal '() problems)))

(define-test inlines-ratchet-empty
  :parent inlines
  :description "Every kind of the inlines area has a renderer."
  (is equal '() (html:unrendered-kinds :inlines)))
