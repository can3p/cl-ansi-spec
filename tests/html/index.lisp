;;;; tests/html/index.lisp
;;;;
;;;; Tests of the index pages (docs/site.md, "Index and style"): the group
;;;; pages and the page listing them, on the small document of the page
;;;; tests, and the stylesheet and the script as files.

(in-package #:cl-ansi-spec/tests)

(define-test index-pages
  :parent html
  :description "The index page kinds, the stylesheet and the script.")

(defun index-test-page-text (path)
  "The text of the index page at PATH of the small site, its page kinds all
registered."
  (shell-test-page-text (shell-test-site) path))

(define-test index-group-page
  :parent index-pages
  (let ((text (index-test-page-text "index/c.html")))
    (true (shell-test-contains
           text "<h1>Index: C</h1>"
           "<nav class=\"index-groups\" aria-label=\"Groups\">"
           "<a href=\"c.html\" aria-current=\"page\">C</a>"
           "<a href=\"other.html\">Other</a>"
           "<form class=\"index-filter\" hidden role=\"search\" data-empty=\"No entries.\">"
           "<input type=\"search\" id=\"index-filter\" autocomplete=\"off\">"))
    (true (shell-test-contains
           text
           ;; Two index entries "car" are one term: the first links to its
           ;; anchor, the repeat to the numbered one, named by its page.
           "<li class=\"index-term\" data-term=\"car\">"
           "<a href=\"../sections/_53cope.html#idx-car\" class=\"index-text index-kind-ref\">car</a>"
           "<a href=\"../sections/_53cope.html#idx-car~2\">1.1 Scope</a>"))
    (false (search "*x*" text) "The other group's entry is not listed.")))

(define-test index-group-page-orders-terms
  :parent index-pages
  (let ((text (index-test-page-text "index/c.html")))
    (true (< (search "data-term=\"car\"" text) (search "data-term=\"cons\"" text))
          "Terms in alphabetical order, case ignored.")
    (true (search "class=\"index-text index-kind-term\">Cons</a>" text))))

(define-test index-other-page
  :parent index-pages
  (let ((text (index-test-page-text "index/other.html")))
    (true (shell-test-contains
           text "<h1>Index: Other</h1>"
           "href=\"../sections/_53cope.html#idx-_2Ax_2A\""))))

(define-test index-index-page
  :parent index-pages
  (let ((text (index-test-page-text "index/index.html")))
    (true (shell-test-contains
           text "<h1>Index</h1>"
           "<a href=\"c.html\">C</a> — <span class=\"index-count\">3 entries</span>"
           "<a href=\"other.html\">Other</a> — <span class=\"index-count\">1 entry</span>"))))

(define-test index-pages-links-sound
  :parent index-pages
  :description "Every href the index pages write resolves to a page.  The anchors
themselves are written by the renderers of the other areas, which this
test does not run, so a missing id is not checked here (the whole-site
test does)."
  (let ((site (shell-test-site))
        (html:*page-kinds* (let ((table (make-hash-table)))
                             (dolist (kind '(:index-index :index-group :document :chapter
                                             :section :dictionary-entry))
                               (let ((writer (html:find-page-kind kind)))
                                 (when writer (setf (gethash kind table) writer))))
                             table)))
    (dolist (page (html:page-map-pages (html:site-page-map site)))
      (with-output-to-string (stream) (html:write-page page site stream)))
    (is equal '() (remove-if-not (lambda (problem)
                                   (and (search "index/" (html:link-problem-from problem))
                                        (not (search "no id " (html:link-problem-reason problem)))))
                                 (html:link-problems (html:site-records site))))))

(define-test index-no-problems
  :parent index-pages
  (let ((site (shell-test-site)))
    (dolist (path '("index/index.html" "index/c.html" "index/other.html"))
      (index-test-page-text path)
      (shell-test-page-text site path))
    (false (find-if (lambda (problem) (search "index/" (html:site-problem-page problem)))
                    (html:site-report-problems (html:site-site-report site))))))

(defun index-test-asset (name)
  (uiop:read-file-string (merge-pathnames name (asdf:system-relative-pathname
                                                 "cl-ansi-spec" "src/html/assets/"))))

(define-test site-stylesheet
  :parent index-pages
  (let ((css (index-test-asset "site.css")))
    (true (shell-test-contains css "prefers-color-scheme: dark" "max-width: 36rem"))
    (is = (count #\{ css) (count #\} css) "Braces balance.")
    (false (search "style=" css))
    (dolist (class '("term-ref" "param" "unresolved" "unrendered" "display-math" "eqno"
                     "index-terms" "index-filter" "site-nav"))
      (true (search (format nil ".~A" class) css) class))))

(define-test filter-script
  :parent index-pages
  (let ((js (index-test-asset "filter.js")))
    (true (shell-test-contains js "form.index-filter" "li.index-term" "data-term"))
    (true (shell-test-contains js "role" "status" "addEventListener"))))
