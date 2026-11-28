;;;; tests/html/render.lisp
;;;;
;;;; Tests of the renderer table: every kind of the registry has a
;;;; renderer or is listed in its area's ratchet (which only shrinks),
;;;; one renderer per kind, the visible fallback for a kind without one,
;;;; the attributes of placed nodes, and the plain text of titles.

(in-package #:cl-ansi-spec/tests)

(define-test render
  :parent html
  :description "The renderer table, RENDER and the unrendered fallback.")

(defun render-test-ratchet (area)
  "The kinds tests/html/unrendered-<area>.sexp lists."
  (with-open-file (in (asdf:system-relative-pathname
                       "cl-ansi-spec" (format nil "tests/html/unrendered-~(~A~).sexp" area)))
    (with-standard-io-syntax
      (let ((*read-eval* nil))
        (read in)))))

(define-test render-ratchets
  :parent render
  :description "Each area's kinds without a renderer are exactly those its
ratchet lists: a kind that gains a renderer is taken out of the file, and
none may be added."
  (dolist (area model:*areas*)
    (let ((listed (render-test-ratchet area))
          (unrendered (html:unrendered-kinds area)))
      (is equal '() (set-difference unrendered listed)
          "Kinds of ~(~A~) without a renderer, not in its ratchet." area)
      (is equal '() (set-difference listed unrendered)
          "Kinds of ~(~A~) with a renderer, still in its ratchet." area)))
  ;; Every renderer renders a declared kind.
  (is equal '() (set-difference (html:renderer-kinds) (model:node-kinds))))

(define-test render-one-per-kind
  :parent render
  (let ((html:*renderers* (make-hash-table)))
    (html::render-register :param (lambda (node emitter) (declare (ignore node emitter))) "a.lisp")
    (html::render-register :param (lambda (node emitter) (declare (ignore node emitter))) "a.lisp")
    (fail (html::render-register :param (lambda (node emitter) (declare (ignore node emitter)))
                                 "b.lisp"))
    (is equal '(:param) (html:renderer-kinds))))

(defun render-test-page (node)
  "The page map of a document holding NODE in its chapter, and that
chapter's page."
  (let* ((document (pages-test-node :document :version "1"
                                    :chapters (list (pages-test-node :chapter :id "C" :number "1"
                                                                     :title '("C")
                                                                     :children (list node)))))
         (map (html:build-page-map document)))
    (html:page-at map "chapters/_43.html")))

(defun render-test-string (node function &optional (report (html:make-site-report)))
  "What FUNCTION, called with an emitter of the page NODE is on, writes."
  (with-output-to-string (stream)
    (funcall function (html:make-emitter stream "chapters/_43.html"
                                         :page (render-test-page node) :report report))))

(define-test render-unrendered
  :parent render
  (let* ((html:*renderers* (make-hash-table))
         (report (html:make-site-report))
         (paragraph (pages-test-node :paragraph :content (list "a < b " (pages-test-node :code :content '("x")))))
         (out (render-test-string paragraph (lambda (e) (html:render paragraph e)) report)))
    (is string= (format nil "<div class=\"unrendered\" id=\"defect-1\" data-kind=\"paragraph\" ~
                             data-src=\"test.tex:1\"><span class=\"unrendered-kind\">paragraph</span>~
                             a &lt; b <span class=\"unrendered\" id=\"defect-2\" data-kind=\"code\" ~
                             data-src=\"test.tex:1\"><span class=\"unrendered-kind\">code</span>x</span>~
                             </div>~%")
        out)
    (is equal '(:unrendered :unrendered) (mapcar #'html:site-problem-kind (html:site-report-problems report)))
    (is string= "No renderer for :paragraph."
        (html:site-problem-message (first (html:site-report-problems report))))
    (is string= "chapters/_43.html" (html:site-problem-page (first (html:site-report-problems report))))
    ;; A block kind inside phrasing content falls back to a span.
    (is string= "<p><span class=\"unrendered\" id=\"defect-1\" data-kind=\"paragraph\" data-src=\"test.tex:1\"><span class=\"unrendered-kind\">paragraph</span></span></p>
"
        (render-test-string paragraph (lambda (e)
                                        (html:with-element (e :p)
                                          (html:render (pages-test-node :paragraph) e)))))))

(define-test render-unrendered-leaf
  :parent render
  (let ((html:*renderers* (make-hash-table))
        (ref (pages-test-node :term-ref :text "car")))
    (is string= "<span class=\"unrendered\" id=\"defect-1\" data-kind=\"term-ref\" data-src=\"test.tex:1\"><span class=\"unrendered-kind\">term-ref</span>car</span>"
        (render-test-string ref (lambda (e) (html:render ref e))))))

(define-test render-uses-renderers
  :parent render
  (let ((html:*renderers* (make-hash-table)))
    (html:define-renderer :param (node emitter)
      (html:emit-element emitter :var '(:class "param") (model:node-field-value node :name)))
    (let ((param (pages-test-node :param :name "list")))
      (is string= "<var class=\"param\">list</var>—a &amp;"
          (render-test-string param (lambda (e) (html:render (list param "—a &" nil) e)))))))

(define-test render-placed-attributes
  :parent render
  (let* ((report (html:make-site-report))
         (one (pages-test-node :figure :id "F" :number "1-1"))
         (two (pages-test-node :figure :id "F" :number "1-2"))
         (section (pages-test-node :section :id "S" :level 1 :children (list one two)))
         (page (html:page-at (html:page-map (render-test-page section)) "sections/_53.html")))
    (with-output-to-string (stream)
      (let ((emitter (html:make-emitter stream (html:page-path page) :page page :report report)))
        (is equal '(:id "fig-_46" :data-src "test.tex:1") (html:placed-attributes one emitter))
        (is equal '(:id "fig-_46~2" :data-src "test.tex:1") (html:placed-attributes two emitter))
        (is equal '(:id nil :data-src "test.tex:1") (html:placed-attributes section emitter))))
    (let ((problems (html:site-report-problems report)))
      (is equal '(:duplicate-fragment) (mapcar #'html:site-problem-kind problems))
      (is string= "fig-_46~2" (html:site-problem-fragment (first problems))))))

(define-test render-plain-text
  :parent render
  (is string= "The list function"
      (html:plain-text (list "The " (pages-test-node :code :content (list "list"))
                             " " (pages-test-node :term-ref :text "function"))))
  (is string= "x" (html:plain-text (pages-test-node :param :name "x"))))
