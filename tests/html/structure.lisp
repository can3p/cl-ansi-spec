;;;; tests/html/structure.lisp
;;;;
;;;; Tests of the structure renderers and page kinds on the page-map test
;;;; document: headings with numbers, the contents tables, a dictionary
;;;; section's list of entries, and the previous and next links.

(in-package #:cl-ansi-spec/tests)

(define-test structure
  :parent html
  :description "The renderers and page kinds of the document, chapters and sections.")

(defun structure-test-page-text (site path)
  "The text of the page at PATH of SITE, written through the shell."
  (with-output-to-string (stream)
    (html:write-page (html:page-at (html:site-page-map site) path) site stream)))

(defun structure-test-site-of (document)
  "A site of DOCUMENT with the assets every page links recorded."
  (let ((site (html:make-site document)))
    (dolist (path (append html:*page-assets* (quote ("data/export/manifest.json" "data/sample/manifest.json" "data/schema/model.schema.json"))) site)
      (html:record-file (html:site-records site) path))))

(defun structure-test-site ()
  (structure-test-site-of (structure-test-document)))

(defun structure-test-document ()
  "A document of two chapters, the first with two level-1 sections (the
second a dictionary section of two entries) and a level-2 one."
  (flet ((n (kind &rest initargs) (apply #'pages-test-node kind initargs)))
    (n :document :version "1"
       :chapters
       (list (n :chapter :id "one" :number "1" :title '("First")
                :children
                (list (n :paragraph :content '("before"))
                      (n :section :id "a" :number "1.1" :level 1 :title '("Alpha")
                         :children (list (n :section :id "a/1" :number "1.1.1" :level 2
                                            :title '("Sub")
                                            :children (list (n :paragraph :content '("deep"))))))
                      (n :section :id "b" :number "1.2" :level 1 :title '("Beta")
                         :dictionary t
                         :children (list (n :dictionary-entry :id "e1" :names '("e1")
                                            :entry-kind :function)
                                         (n :dictionary-entry :id "e2" :names '("e2" "e3")
                                            :entry-kind :macro)))))
             (n :chapter :id "two" :number "2" :title '("Second"))))))

(defun structure-test-own-link-problems (site)
  "The hrefs of SITE's link problems that point at the chapters, sections
and entries: the glossary and index pages belong to other steps and may
not exist yet, so links into them are not checked here."
  (remove-if-not (lambda (href)
                   (some (lambda (part) (search part href))
                         '("chapters/" "sections/" "entries/" "#sec-")))
                 (mapcar (function html:link-problem-href)
                         (html:link-problems (html:site-records site)))))

(defun structure-test-write-all (site)
  "Write every page of SITE, so that every href has its page."
  (dolist (page (html:page-map-pages (html:site-page-map site)))
    (write-string (with-output-to-string (stream) (html:write-page page site stream)))))

(define-test structure-document-page
  :parent structure
  (let* ((site (structure-test-site))
         (text (structure-test-page-text site "index.html")))
    (true (search "<h1>The Common Lisp standard, readable and machine-readable.</h1>" text))
    (true (search "<h2>Contents</h2>" text))
    (true (search "<ol class=\"contents\">" text))
    (true (search "<a href=\"chapters/one.html\"><span class=\"number\">1</span> <span class=\"title\">First</span></a>" text)
          "chapter link")
    (true (search "<a href=\"sections/a.html\"><span class=\"number\">1.1</span>" text)
          "its sections are listed under it")
    (structure-test-write-all site)
    (is equal (quote ()) (structure-test-own-link-problems site))))

(define-test structure-chapter-page
  :parent structure
  (let* ((site (structure-test-site))
         (text (structure-test-page-text site "chapters/one.html")))
    (true (search "<article class=\"chapter\">" text))
    (true (search "<h1><span class=\"number\">1</span> <span class=\"title\">First</span></h1>" text))
    ;; The blocks before the first section are rendered; the sections only listed.
    (true (search "before" text))
    (true (search "<nav class=\"toc\">" text))
    (true (search "<a href=\"../sections/b.html\">" text))
    (false (search "deep" text))
    ;; Its sibling chapter is next, and there is no previous one.
    (true (search "<a rel=\"next\" href=\"two.html\"><span class=\"sibling-direction\">Next →</span><span class=\"sibling-title\">2 Second</span></a>" text))
    (false (search "rel=\"prev\"" text))))

(define-test structure-section-page
  :parent structure
  (let* ((site (structure-test-site))
         (alpha (structure-test-page-text site "sections/a.html"))
         (beta (structure-test-page-text site "sections/b.html")))
    (true (search "<section class=\"section level-1\" data-src=\"test.tex:1\">" alpha))
    (true (search "<h1><span class=\"number\">1.1</span> <span class=\"title\">Alpha</span></h1>" alpha))
    ;; A subsection is inline, one heading level down, with its fragment and a contents entry.
    (true (search "<section class=\"section level-2\" id=\"sec-a_2F1\" data-src=\"test.tex:1\">" alpha))
    (true (search "<h2><span class=\"number\">1.1.1</span>" alpha))
    (true (search "<a href=\"#sec-a_2F1\">" alpha))
    (true (search "deep" alpha))
    (true (search "<a rel=\"next\" href=\"b.html\"><span class=\"sibling-direction\">Next →</span><span class=\"sibling-title\">1.2 Beta</span></a>" alpha))
    ;; A dictionary section lists its entries, which have pages of their own.
    ;; The documentation layout: the chapter's sidebar with the page marked, the breadcrumbs.
    (true (search "<aside class=\"sidebar\"" beta))
    (true (search "<a href=\"b.html\" aria-current=\"page\">1.2 Beta</a>" beta))
    (true (search "<a href=\"../entries/e1.html\" class=\"entry-link\">e1</a>" beta))
    (true (search "<nav class=\"breadcrumbs\"" beta))
    (true (search "<section class=\"section level-1 dictionary\"" beta))
    (true (search "<ul class=\"entry-list\">" beta))
    (true (search "<a href=\"../entries/e1.html\">e1</a> <span class=\"entry-kind\">Function</span>" beta))
    (true (search "<a href=\"../entries/e2.html\">e2, e3</a> <span class=\"entry-kind\">Macro</span>" beta))
    (true (search "<a rel=\"prev\" href=\"a.html\"><span class=\"sibling-direction\">← Previous</span><span class=\"sibling-title\">1.1 Alpha</span></a>" beta))
    (structure-test-write-all site)
    (is equal (quote ()) (structure-test-own-link-problems site))))

(define-test structure-no-unrendered
  :parent structure
  :description "No node of the test document is written as unrendered."
  (let ((site (structure-test-site)))
    (dolist (page (html:page-map-pages (html:site-page-map site)))
      (when (member (html:page-kind page) '(:document :chapter :section :dictionary-entry))
        (structure-test-page-text site (html:page-path page))))
    (is equal '()
        (mapcar (lambda (problem)
                  (cons (html:site-problem-kind problem)
                        (model:node-kind (html:site-problem-node problem))))
                (html:site-report-problems (html:site-site-report site))))))
