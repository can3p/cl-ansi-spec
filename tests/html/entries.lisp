;;;; tests/html/entries.lisp
;;;;
;;;; Tests of the entry renderers and page kind: the page of an entry
;;;; made by hand, each signature as the sources set it, and the real
;;;; entry endp built from dict-conses.tex.

(in-package #:cl-ansi-spec/tests)

(define-test entries
  :parent html
  :description "The renderers and page kind of the dictionary entries.")

(defun entries-test-site ()
  "A site of the page-map test document with the assets every page links recorded."
  (let ((site (html:make-site (pages-test-document))))
    (dolist (path (append html:*page-assets* (quote ("data/export/manifest.json" "data/sample/manifest.json" "data/schema/model.schema.json"))) site)
      (html:record-file (html:site-records site) path))))

(defun entries-test-render (node)
  "NODE rendered by itself, as a string, on a page of its own."
  (let* ((site (html:make-site (pages-test-node :document :version "1")))
         (page (html:find-page (html:site-page-map site) :about)))
    (remove #\Newline
            (with-output-to-string (stream)
              (html:render node (html:make-emitter stream "about.html" :page page :site site
                                                                       :report (html:site-site-report site)))))))

(defun entries-test-signature (kind &rest initargs)
  (entries-test-render (apply #'pages-test-node kind initargs)))

(defun entries-test-own-link-problems (site)
  "The hrefs of SITE's link problems that point at the chapters, sections
and entries: the glossary and index pages belong to other steps and may
not exist yet, so links into them are not checked here."
  (remove-if-not (lambda (href)
                   (some (lambda (part) (search part href))
                         '("chapters/" "sections/" "entries/" "#sec-")))
                 (mapcar (function html:link-problem-href)
                         (html:link-problems (html:site-records site)))))

(defun entries-test-write-all (site)
  "Write every page of SITE, so that every href has its page."
  (dolist (page (html:page-map-pages (html:site-page-map site)))
    (write-string (with-output-to-string (stream) (html:write-page page site stream)))))

(define-test entries-operator-signature
  :parent entries
  (is string=
      (format nil "<div class=\"signature operator-signature\" data-operator=\"function\"><div class=\"syntax-line\"><span class=\"name\">endp</span> <span class=\"lambda-list\">list</span> <span class=\"arrow\">~A</span> <span class=\"values\">generalized-boolean</span></div></div>"
              html:*entry-arrow*)
      (entries-test-signature :operator-signature :operator :function :names '("endp")
                                                  :lambda-list '("list") :values '("generalized-boolean")))
  ;; Several names: one line each, sharing lambda list and values.
  (let ((text (entries-test-signature :operator-signature :operator :function
                                      :names '("rplaca" "rplacd") :lambda-list '("cons object"))))
    (is = 2 (count-substrings "<div class=\"syntax-line\">" text))
    (false (search "arrow" text)))
  ;; No return: the bar, hidden from the reader, and a data attribute.
  (let ((text (entries-test-signature :operator-signature :operator :macro :names '("abort")
                                      :no-return t)))
    (true (search "data-no-return=\"true\"" text))
    (true (search (format nil "<span class=\"no-return\" aria-hidden=\"true\">~A</span>"
                          html:*entry-no-return-mark*)
                  text))))

(defun count-substrings (needle text)
  (loop for start = 0 then (+ found (length needle))
        for found = (search needle text :start2 start)
        while found count t))

(define-test entries-other-signatures
  :parent entries
  (true (search "<div class=\"syntax-line\">(setf (<span class=\"name\">nth</span> <span class=\"lambda-list\">n list</span>) <span class=\"new-value\">new-object</span>)</div>"
                (entries-test-signature :setf-signature :names '("nth") :lambda-list '("n list")
                                                        :new-value '("new-object"))))
  (is string=
      "<div class=\"signature variable-signature constant\"><div class=\"syntax-line\"><span class=\"name\">pi</span></div></div>"
      (entries-test-signature :variable-signature :name "pi" :constant t))
  (true (search "<div class=\"syntax-line\">(<span class=\"name\">cons</span> <span class=\"lambda-list\">car-typespec</span>)</div>"
                (entries-test-signature :type-signature :name "cons" :syntax '("car-typespec")))))

(define-test entries-parts
  :parent entries
  (let ((text (entries-test-render
               (pages-test-node :part :title "Side Effects" :none t :confidence "."))))
    (is string= "<section class=\"part part-side-effects\"><h2>Side Effects</h2><p class=\"none\">None.</p></section>"
        text))
  ;; A part that says None keeps its content.
  (true (search ">x<"
                (entries-test-render
                 (pages-test-node :part :title "Notes" :none t
                                        :content (list (pages-test-node :paragraph :content '("x"))))))))

(define-test entries-page
  :parent entries
  (let* ((site (entries-test-site))
         (text (with-output-to-string (stream)
                 (html:write-page (html:page-at (html:site-page-map site) "entries/car.html")
                                  site stream))))
    (true (search "<article class=\"entry\" data-src=\"test.tex:1\">" text))
    (true (search "<h1><span class=\"name\">car</span><span class=\"name-separator\">, </span><span class=\"name\">cdr</span></h1>" text))
    (true (search "<p class=\"entry-kind kind-accessor\"><span class=\"kind-badge\">Accessor</span></p>" text))
    (true (search "<section class=\"part part-" text))
    ;; The rail links the parts, each section has the fragment it links.
    (true (search "<aside class=\"rail\"" text))
    (true (search "<a href=\"#part-" text))
    (true (search " id=\"part-" text))
    ;; The only entry of its section: no sibling links.
    (false (search "rel=\"prev\"" text))
    (entries-test-write-all site)
    (is equal (quote ()) (entries-test-own-link-problems site))))

(define-test entries-real-endp
  :parent entries
  :description "endp, built from dict-conses.tex, is written with every part,
its syntax line and no unrendered node but the inlines other steps render."
  (let* ((nodes (model:build-fixture "chap-14" :file "dict-conses.tex" :lines '(1702 1759)))
         (entry (find :dictionary-entry (remove-if #'stringp nodes) :key #'model:node-kind))
         (text (entries-test-render entry)))
    (true entry)
    (true (search "<span class=\"name\">endp</span>" text))
    (true (search "<p class=\"entry-kind kind-function\"><span class=\"kind-badge\">Function</span></p>" text))
    (true (search "<h2>Syntax</h2>" text))
    (true (search "<div class=\"signature operator-signature\"" text))
    (true (search "<h2>Description</h2>" text))
    (true (search "<h2>Side Effects</h2><p class=\"none\">None.</p>" text))
    (true (search "<h2>Exceptional Situations</h2>" text))))
