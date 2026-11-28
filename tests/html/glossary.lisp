;;;; tests/html/glossary.lisp
;;;;
;;;; Tests of the glossary renderers and page kinds (src/html/glossary.lisp)
;;;; on real lines of concept-glossary.tex: a group page with stress marks,
;;;; numbered senses and examples, and glossary/index.html.

(in-package #:cl-ansi-spec/tests)

(define-test glossary-site
  :parent html
  :description "The glossary's renderers and page kinds.")

(defun glossary-site-groups (first last)
  "The glossary groups built from concept-glossary.tex's lines FIRST to LAST."
  (remove-if-not (lambda (node) (and (typep node 'model:node)
                                     (eq (model:node-kind node) :glossary-group)))
                 (model:build-fixture "chap-26" :file "concept-glossary.tex"
                                                :lines (list first last))))

(defun glossary-site-site (groups)
  "A site whose document holds GROUPS in a glossary section."
  (html:make-site
   (pages-test-node
    :document :version "1"
    :chapters (list (pages-test-node
                     :chapter :id "G" :number "26" :title '("Glossary")
                     :children (list (pages-test-node :section :id "Glossary" :level 1
                                                                :title '("Glossary")
                                                                :children groups)))))))

(defun glossary-site-page-text (site path)
  "The text of the page at PATH of SITE."
  (with-output-to-string (stream)
    (html:write-page (html:page-at (html:site-page-map site) path) site stream)))

(defun glossary-site-contains (text &rest parts)
  "True when TEXT contains each of PARTS."
  (every (lambda (part) (search part text)) parts))

(define-test glossary-site-group-page
  :parent glossary-site
  (let* ((groups (glossary-site-groups 673 740))
         (site (glossary-site-site groups))
         (text (glossary-site-page-text site "glossary/c.html")))
    (is = 1 (length groups))
    (true (glossary-site-contains
           text
           "<title>Glossary: C"
           "<h1>Glossary: C</h1>"
           "<article class=\"glossary-entry\" id=\"g-cddr\" data-src=\"concept-glossary.tex:731\">"
           "<dfn>cddr</dfn>"
           "<span class=\"stress primary\">ˈ</span>"
           "<span class=\"stress secondary\">ˌ</span>"
           "<span class=\"part-of-speech noun\">n.</span>"
           "<ol class=\"senses\">"
           "<li value=\"1\">"))
    (is equal '()
        (remove-if-not (lambda (kind) (member kind '(:glossary-group :glossary-entry :glossary-sense
                                                     :glossary-example :stress)))
                       (mapcar (lambda (problem) (model:node-kind (html:site-problem-node problem)))
                               (html:site-report-problems (html:site-site-report site))))
        "no glossary node is written as unrendered")))

(define-test glossary-site-index-page
  :parent glossary-site
  (let* ((groups (glossary-site-groups 673 740))
         (site (glossary-site-site groups))
         (text (glossary-site-page-text site "glossary/index.html")))
    (true (glossary-site-contains
           text
           "<h1>Glossary</h1>"
           "<a href=\"c.html\">C</a>"
           "<a href=\"c.html#g-cddr\">cddr</a>"))))

(define-test glossary-site-labels
  :parent glossary-site
  :description "Every part of speech and usage of the model has its label."
  (dolist (key (mapcar #'first (model::enum-values (model::find-enum 'part-of-speech))))
    (true (assoc key html::*glossary-part-of-speech-labels*)))
  (dolist (key (mapcar #'first (model::enum-values (model::find-enum 'usage))))
    (true (assoc key html::*glossary-usage-labels*)))
  (dolist (key (mapcar #'first (model::enum-values (model::find-enum 'stress))))
    (true (assoc key html::*glossary-stress-marks*))))
