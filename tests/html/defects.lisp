;;;; tests/html/defects.lisp
;;;;
;;;; Tests of defects.html on a small document with an unresolved
;;;; reference: the counts by kind, one section per kind, items with
;;;; their message and file:line, links to where a problem is rendered.

(in-package #:cl-ansi-spec/tests)

(define-test defects-page
  :parent html
  :description "defects.html from the build report and the site report.")

(defun defects-test-site ()
  "A site of PAGES-TEST-DOCUMENT whose build report holds an unresolved
reference at line 4 of test.tex, a TeX error without a node, and whose
site report holds the unresolved reference rendered on the entry's page,
the fallback of a node and a duplicate fragment."
  (let* ((document (pages-test-document))
         (reference (defects-test-reference))
         (build (cl-ansi-spec/model:make-build-report
                 (list (cl-ansi-spec/model:make-problem :unresolved-term (test-span 4 40 45)
                                           :message "No glossary entry for car.")
                       (cl-ansi-spec/model:make-problem :tex-error (test-span 9 90 99 "chap-9.tex")
                                           :message "Undefined control sequence.")
                       (cl-ansi-spec/model:make-problem :unresolved-reference (test-span 7 70 75)
                                           :message "No section Nowhere."))))
         (site (html:make-site document :build-report build :commit "abc")))
    (let ((emitter (html:make-emitter (make-broadcast-stream) "entries/car.html"
                                      :records (html:site-records site)
                                      :report (html:site-site-report site))))
      (html:note-site-problem emitter :unresolved-reference reference "No glossary entry for car.")
      (html:note-site-problem emitter :unrendered reference "No renderer for term-ref."))
    site))

(defun defects-test-reference ()
  "A term reference whose span is the one of the build report's first problem."
  (cl-ansi-spec/model:make-node :term-ref :span (test-span 4 40 45) :text "car"))

(defun defects-test-text (site)
  "defects.html of SITE."
  (dolist (page (html:page-map-pages (html:site-page-map site)))
    (html:record-file (html:site-records site) (html:page-path page)))
  (with-output-to-string (stream)
    (html:write-page (html:page-at (html:site-page-map site) "defects.html") site stream)))

(define-test defects-page-sections
  :parent defects-page
  (let* ((site (defects-test-site))
         (text (defects-test-text site))
         (groups (html:defects-groups site)))
    (is = (+ (length cl-ansi-spec/model:*problem-kinds*) (length html:*site-problem-kinds*)) (length groups))
    (dolist (group groups)
      (true (search (format nil "id=\"~A\"" (html:defects-group-id group)) text)))
    (is equal '(1 1 1) (mapcar (lambda (kind)
                                 (length (html:defects-group-items
                                          (find kind groups :key #'html:defects-group-kind
                                                            :test #'eq))))
                               '(:unresolved-term :tex-error :unresolved-reference)))
    (true (search "<tfoot>" text))
    (true (search "None." text) "Kinds without a problem say so.")))

(define-test defects-page-items
  :parent defects-page
  (let ((text (defects-test-text (defects-test-site))))
    (true (search "Undefined control sequence." text))
    (true (search "<code class=\"defect-span\">chap-9.tex:9</code>" text))
    (true (search "<code class=\"defect-span\">test.tex:4</code>" text))
    (is = 3 (test-count-matches "class=\"defect-place\"" text)
        "The unresolved term and the two site problems link to where they are rendered.")
    (true (search "href=\"entries/car.html#defect-1\"" text))
    (true (search "href=\"entries/car.html#defect-2\"" text))))

