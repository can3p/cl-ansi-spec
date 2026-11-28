;;;; tests/html/emit.lisp
;;;;
;;;; Tests of the emitter: escaping, void elements, refused names and
;;;; inline styles, and the link records (ids, internal hrefs, the link
;;;; check), with the site paths' relative URLs.

(in-package #:cl-ansi-spec/tests)

(define-test html
  :parent cl-ansi-spec
  :description "Phase 5, the HTML site.")

(define-test emit
  :parent html
  :description "The emitter and its link records.")

(defun emit-test-string (function &key (path "a/page.html") (records (html:make-link-records)))
  "What FUNCTION, called with an emitter of the page at PATH, writes."
  (with-output-to-string (stream)
    (funcall function (html:make-emitter stream path :records records))))

(define-test emit-escapes
  :parent emit
  (is string= (format nil "<p class=\"a&amp;b &quot;c&quot;\">x &lt;y&gt; &amp; z</p>~%")
      (emit-test-string (lambda (e) (html:emit-element e :p '(:class "a&b \"c\"") "x <y> & z"))))
  (is string= "<span>1</span>"
      (emit-test-string (lambda (e) (html:with-element (e :span) (html:emit-text e 1))))))

(define-test emit-attributes
  :parent emit
  (is string= "<details open class=\"x y\"><summary>s</summary>
</details>
"
      (emit-test-string (lambda (e)
                          (html:with-element (e :details :open t :hidden nil :class '("x" nil "y"))
                            (html:emit-element e :summary '() "s")))))
  (fail (emit-test-string (lambda (e) (html:emit-element e :p '(:style "color: red")))))
  (fail (emit-test-string (lambda (e) (html:emit-element e :p '(:|Class| "x")))))
  (fail (emit-test-string (lambda (e) (html:emit-element e :|p| '()))))
  (fail (emit-test-string (lambda (e) (html:emit-element e :|A B| '())))))

(define-test emit-void-elements
  :parent emit
  (is string= "<br><meta charset=\"utf-8\">
"
      (emit-test-string (lambda (e) (html:emit-void e :br) (html:emit-void e :meta :charset "utf-8"))))
  (fail (emit-test-string (lambda (e) (html:emit-element e :br '()))))
  (fail (emit-test-string (lambda (e) (html:emit-void e :p))))
  (fail (emit-test-string (lambda (e) (html:with-element (e :script) (html:emit-text e "x"))))))

(define-test emit-no-newline-in-pre
  :parent emit
  (is string= "<pre><code><span>a</span>
<div>b</div></code></pre>
"
      (emit-test-string (lambda (e)
                          (html:with-element (e :pre)
                            (html:with-element (e :code)
                              (html:emit-element e :span '() "a")
                              (html:emit-text e (string #\Newline))
                              (html:emit-element e :div '() "b")))))))

(define-test emit-phrasing
  :parent emit
  (emit-test-string (lambda (e)
                      (false (html:emitter-phrasing-p e))
                      (html:with-element (e :div)
                        (false (html:emitter-phrasing-p e))
                        (html:with-element (e :p)
                          (html:with-element (e :em)
                            (true (html:emitter-phrasing-p e))))))))

(define-test emit-relative-urls
  :parent emit
  (is string= "../index.html" (html:relative-url "entries/car.html" "index.html"))
  (is string= "entries/car.html#x" (html:relative-url "index.html" "entries/car.html" "x"))
  (is string= "cdr.html" (html:relative-url "entries/car.html" "entries/cdr.html"))
  (is string= "#x" (html:relative-url "entries/car.html" "entries/car.html" "x"))
  (is string= "../assets/site.css" (html:relative-url "index/a.html" "assets/site.css"))
  (is equal '("index.html" "top")
      (multiple-value-list (html:resolve-url "entries/car.html" "../index.html#top")))
  (is equal '("entries/car.html" "x") (multiple-value-list (html:resolve-url "entries/car.html" "#x")))
  (is equal '("entries/cdr.html" nil) (multiple-value-list (html:resolve-url "entries/car.html" "./cdr.html")))
  (is equal '(nil nil) (multiple-value-list (html:resolve-url "index.html" "../x.html")))
  (is equal '(nil nil) (multiple-value-list (html:resolve-url "a/b.html" "/x.html"))))

(define-test emit-link-records
  :parent emit
  (let ((records (html:make-link-records)))
    (emit-test-string (lambda (e)
                        (html:emit-element e :h1 '(:id "top"))
                        (html:emit-element e :a '(:href "../b.html#there"))
                        (html:emit-element e :a '(:href "#top"))
                        (html:emit-element e :a '(:href "#"))
                        (html:emit-element e :a '(:href "https://example.org/x"))
                        (html:emit-element e :a '(:href "mailto:x@example.org")))
                      :path "a/page.html" :records records)
    ;; Writing a page again forgets its earlier ids.
    (dotimes (i 2)
      (emit-test-string (lambda (e) (html:emit-element e :p '(:id "there")))
                        :path "b.html" :records records))
    (is equal '("a/page.html" "b.html") (html:recorded-pages records))
    (is equal '("top") (html:recorded-ids records "a/page.html"))
    (is equal '() (html:link-problems records))))

(define-test emit-link-problems
  :parent emit
  (let ((records (html:make-link-records)))
    (html:record-file records "assets/site.css")
    (emit-test-string (lambda (e)
                        (html:emit-void e :link :rel "stylesheet" :href "assets/site.css")
                        (html:emit-element e :a '(:href "missing.html"))
                        (html:emit-element e :a '(:href "page.html#nowhere"))
                        (html:emit-element e :a '(:href "assets/site.css#x"))
                        (html:emit-element e :a '(:href "../up.html"))
                        (html:emit-element e :p '(:id "twice"))
                        (html:emit-element e :p '(:id "twice")))
                      :path "page.html" :records records)
    (is equal '(("page.html" "twice" "id written 2 times")
                ("page.html" "missing.html" "no page missing.html")
                ("page.html" "page.html#nowhere" "no id nowhere on page.html")
                ("page.html" "assets/site.css#x" "a fragment into a file that is not a page")
                ("page.html" "../up.html" "leaves the site's root"))
        (mapcar (lambda (problem) (list (html:link-problem-from problem)
                                        (html:link-problem-href problem)
                                        (html:link-problem-reason problem)))
                (html:link-problems records)))))
