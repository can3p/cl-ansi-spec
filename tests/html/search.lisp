;;;; tests/html/search.lisp
;;;;
;;;; Symbol search (docs/site.md, "Search"): the records and the data file
;;;; written for the palette, on the small document of the page tests and,
;;;; in whole-site.lisp, on the whole model; the script is checked in the
;;;; browser (docs/site.md), not here.

(in-package #:cl-ansi-spec/tests)

(define-test search-index
  :parent html
  :description "The records of search.json.")

(defun search-test-url-sound-p (url site)
  "True when URL, relative to the root, names a page of SITE written and,
if it has a fragment, an id of that page."
  (let* ((hash (position #\# url))
         (path (subseq url 0 hash))
         (fragment (and hash (subseq url (1+ hash)))))
    (and (member path (html:recorded-pages (html:site-records site)) :test #'string=)
         (or (null fragment)
             (member fragment (html:recorded-ids (html:site-records site) path)
                     :test #'string=)))))

(define-test search-records-of-the-small-document
  :parent search-index
  (let* ((site (shell-test-site))
         (records (html:search-records site)))
    ;; Write every page, so that the link records hold their ids.
    (dolist (page (html:page-map-pages (html:site-page-map site)))
      (shell-test-page-text site (html:page-path page)))
    (flet ((find-record (type name)
             (find-if (lambda (r) (and (eq (first r) type) (string= (second r) name))) records)))
      (is equal '(:symbol "car" "Accessor" "1 Introduction" "entries/car.html")
          (find-record :symbol "car"))
      (is equal '(:symbol "cdr" "Accessor" "1 Introduction" "entries/car.html")
          (find-record :symbol "cdr"))
      (is equal '(:glossary "car" "" "26 Glossary" "glossary/c.html#g-car")
          (find-record :glossary "car"))
      (is equal "1.1" (third (find-record :section "Scope")))
      (is equal "sections/_53cope.html" (fifth (find-record :section "Scope")))
      (is equal "sections/_53cope.html#sec-_53cope_2F1"
          (fifth (find-record :section "More")))
      ;; An index term another record names is not repeated; one more is, once.
      (false (find-record :index "car"))
      (true (find-record :index "*x*"))
      (true (find-record :index "Cons")))
    (is = (length records)
        (length (remove-duplicates records :test #'equalp
                                           :key (lambda (r) (list (first r) (string-downcase (second r)))))))
    (true (every (lambda (r) (search-test-url-sound-p (fifth r) site)) records))
    ;; Symbols, then glossary terms, sections, index terms.
    (is equal (sort (copy-list (mapcar #'first records)) #'< :key (lambda (type) (getf html::*search-types* type)))
        (mapcar #'first records))))

(define-test search-index-json
  :parent search-index
  (let* ((site (shell-test-site))
         (directory (uiop:ensure-directory-pathname
                     (format nil "~Asearch-~D/" (uiop:temporary-directory) (random 1000000000)))))
    (unwind-protect
         (let* ((file (html:write-search-index site directory))
                (data (json:parse-json-file file))
                (records (json:json-get data "r"))
                (chapters (json:json-get data "c")))
           (is = 1 (json:json-get data "v"))
           (is = (length (html:search-records site)) (length records))
           (is equalp #("1 Introduction" "26 Glossary") chapters)
           (is equalp #(0 "car" "Accessor" 0 "entries/car.html") (aref records 0))
           (is = 1 (count #\Newline (uiop:read-file-string file :external-format :utf-8)))
           (true (probe-file file)))
      (uiop:delete-directory-tree directory :validate t :if-does-not-exist :ignore))))
