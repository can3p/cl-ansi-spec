;;;; tests/html/page.lisp
;;;;
;;;; Tests of the page shell and the site's own texts: every page of a
;;;; small document written through the shell (head, navigation, footer)
;;;; with every href sound, the titles, about.html, the entry-kind labels
;;;; checked against the sources, the provenance facts against
;;;; spec/PROVENANCE.md.

(in-package #:cl-ansi-spec/tests)

(define-test page-shell
  :parent html
  :description "The page shell, about.html and the site's own texts.")

(defun shell-test-site ()
  "A site of PAGES-TEST-DOCUMENT, at a commit, with the assets and the data
files about.html links recorded."
  (let ((site (html:make-site (pages-test-document) :commit "0123456789abcdef0123")))
    (dolist (path (append html:*page-assets*
                          '("data/export/manifest.json" "data/sample/manifest.json"
                            "data/schema/model.schema.json")))
      (html:record-file (html:site-records site) path))
    site))

(defun shell-test-page-text (site path)
  "The text of the page at PATH of SITE."
  (with-output-to-string (stream)
    (html:write-page (html:page-at (html:site-page-map site) path) site stream)))

(defun shell-test-contains (text &rest parts)
  "True when TEXT contains each of PARTS."
  (every (lambda (part) (search part text)) parts))

(define-test page-shell-head-and-footer
  :parent page-shell
  (let ((text (shell-test-page-text (shell-test-site) "entries/car.html")))
    (true (eql 0 (search (format nil "<!doctype html>~%<html lang=\"en\">") text)))
    (true (shell-test-contains
           text
           "<meta charset=\"utf-8\">"
           "<title>car, cdr — ANSI Common Lisp draft standard (dpANS3)</title>"
           "<link rel=\"stylesheet\" href=\"../assets/site.css\">"
           "<script src=\"../assets/theme.js\"></script>"
           "<script src=\"../assets/filter.js\" defer></script>"
           "<body class=\"page-dictionary-entry layout-doc\">"
           "<a class=\"site-title\" href=\"../index.html\">"
           "<a href=\"../glossary/index.html\">Glossary</a>"
           "<a class=\"search-open\" href=\"../index/index.html\">"
           "<button class=\"theme-toggle\" type=\"button\" hidden"
           "<aside class=\"sidebar\""
           "<nav class=\"breadcrumbs\""
           "<a href=\"../sources.html\">Sources</a>"
           "<a href=\"../defects.html\">Defects</a>"
           "<main id=\"main\">"
           "Revision 15.17 · commit <a href=\"https://github.com/can3p/cl-ansi-spec/commit/0123456789abcdef0123\" class=\"commit\">0123456789ab</a>"
           "<a href=\"../about.html\">About</a>"))
    (true (search "</footer>
</body>
</html>
" text :from-end t))))

(define-test page-shell-every-page
  :parent page-shell
  :description "Every page of a small site through the shell, each without
its page kind but about.html's: each falls back visibly, and every href
the pages write is sound."
  (let ((site (shell-test-site))
        (html:*page-kinds* (let ((table (make-hash-table)))
                             (setf (gethash :about table) (html:find-page-kind :about))
                             table)))
    (dolist (page (html:page-map-pages (html:site-page-map site)))
      (with-output-to-string (stream) (html:write-page page site stream)))
    (is equal '() (html:link-problems (html:site-records site)))
    (is equal (remove "about.html"
                      (mapcar #'html:page-path (html:page-map-pages (html:site-page-map site)))
                      :test #'string=)
        (remove-duplicates (mapcar #'html:site-problem-page
                                   (html:site-report-problems (html:site-site-report site)))
                           :test #'string= :from-end t)
        "Each page records its fallback, about.html aside.")
    (true (search "aria-current=\"page\">Glossary"
                  (shell-test-page-text site "glossary/index.html")))))

(define-test page-shell-titles
  :parent page-shell
  (let ((map (html:site-page-map (shell-test-site))))
    (is equal '("ANSI Common Lisp draft standard (dpANS3)" "Credits" "1 Introduction"
                "1.1 Scope" "car, cdr" "26 Glossary" "26.1 Glossary" "Glossary: C"
                "Glossary: A" "Glossary" "Index" "Index: C" "Index: Other" "What this site is" "Use it from Common Lisp"
                "The JSON export" "Consuming the exports" "Model reference" "Data" "About"
                "Sources" "Defects")
        (mapcar #'html:page-title (html:page-map-pages map)))))

(define-test page-shell-about
  :parent page-shell
  (let ((text (shell-test-page-text (shell-test-site) "about.html")))
    (true (shell-test-contains
           text "<h1>About</h1>"
           "<a href=\"defects.html\">defects page</a>"
           "<a href=\"sources.html\">sources page</a>"
           "<a href=\"data/export/manifest.json\">the whole export</a>"
           "<a href=\"https://github.com/can3p/cl-ansi-spec\">cl-ansi-spec</a>"
           "from revision 15.17 of the draft, at commit <code>0123456789abcdef0123</code>."))
    (false (search "unrendered" text))))

(defun shell-test-ftype-texts ()
  "The texts of every \\ftype{…} in the pristine sources."
  (let ((texts '()))
    (dolist (file (uiop:directory-files (asdf:system-relative-pathname "cl-ansi-spec" "spec/tex/")
                                           "*.tex"))
      (let ((text (uiop:read-file-string file)))
        (loop for start = (search "\\ftype{" text) then (search "\\ftype{" text :start2 end)
              for end = (and start (position #\} text :start start))
              while end
              do (pushnew (subseq text (+ start 7) end) texts :test #'string=))))
    texts))

(define-test page-shell-entry-kind-labels
  :parent page-shell
  :description "Each entry kind has a label, the \\ftype text the sources give it."
  (let ((texts (shell-test-ftype-texts)))
    (dolist (value (model:enum-values (model:find-enum 'model::entry-kind)))
      (let ((label (html:entry-kind-label (first value))))
        (true (member label texts :test #'string=) "~S is no \\ftype of the sources." label)))
    (is = (length (model:enum-values (model:find-enum 'model::entry-kind)))
        (length html:*entry-kind-labels*))))

(defun shell-test-squeeze (text)
  "TEXT with each run of whitespace made one space."
  (with-output-to-string (out)
    (let ((space nil))
      (loop for char across text
            do (if (member char '(#\Space #\Tab #\Newline))
                   (setf space t)
                   (progn (when space (write-char #\Space out) (setf space nil))
                          (write-char char out)))))))

(define-test page-shell-provenance
  :parent page-shell
  :description "Each provenance fact sources.html states is in spec/PROVENANCE.md."
  (let ((text (shell-test-squeeze (uiop:read-file-string
                                   (asdf:system-relative-pathname "cl-ansi-spec"
                                                                  "spec/PROVENANCE.md")))))
    (loop for (key value) on html:*provenance* by #'cddr
          do (true (search (shell-test-squeeze value) text) "~S is not in PROVENANCE.md." key))))

(define-test page-shell-labels
  :parent page-shell
  (dolist (key '(:contents :glossary :index :sources :defects :about :index-other :none))
    (true (stringp (html:navigation-label key))))
  (fail (html:navigation-label :no-such-label)))
