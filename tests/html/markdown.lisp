;;;; tests/html/markdown.lisp
;;;;
;;;; The Markdown reader (docs/site.md, "Documentation pages"): each
;;;; construct of the subset, the errors for what is outside it (with
;;;; file and line), heading ids, the code renderer's seam, the links of
;;;; the documents, and that every registered document is in the subset.

(in-package #:cl-ansi-spec/tests)

(define-test markdown
  :parent html
  :description "The Markdown reader and the documentation pages.")

(defun markdown-test-html (source &key (path "guide/x.html"))
  "SOURCE, Markdown, as the HTML the emitter writes for it, the line ends
the emitter adds after a tag removed."
  (let ((text (with-output-to-string (stream)
                (html:markdown-emit (html:make-emitter stream path) (html:read-markdown source)))))
    (with-output-to-string (out)
      (loop for char across text
            for previous = nil then last
            for last = char
            unless (and (char= char #\Newline) (eql previous #\>))
              do (write-char char out)))))

(defun markdown-test-error (source)
  "The message of the error reading SOURCE, or NIL."
  (handler-case (progn (html:read-markdown source :file "t.md") nil)
    (html:markdown-error (condition) (princ-to-string condition))))

(defmacro markdown-test-is (expected source)
  "Check that SOURCE renders as EXPECTED (line ends after tags ignored)."
  `(is string= ,expected (markdown-test-html ,source)))

(define-test markdown-blocks
  :parent markdown
  (markdown-test-is "<h1 id=\"a-b\">A <code>b</code></h1><p>one
two</p>"
                    (format nil "# A `b`~%~%one~%two"))
  (markdown-test-is "<h2 id=\"x\">X</h2><h2 id=\"x-2\">X</h2>"
                    (format nil "## X~%~%## X"))
  (markdown-test-is "<ul><li>a<ul><li>b</li></ul></li><li>c</li></ul>"
                    (format nil "- a~%  - b~%- c"))
  (markdown-test-is "<ol start=\"3\"><li>x
y</li><li>z</li></ol>"
                    (format nil "3. x~%   y~%4. z"))
  (markdown-test-is "<ul><li><p>a</p><p>b</p></li><li><p>c</p></li></ul>"
                    (format nil "- a~%~%  b~%~%- c"))
  (markdown-test-is "<blockquote><p>q</p></blockquote>" "> q")
  (markdown-test-is "<p>a
b</p>" (format nil "<!-- hidden~%-->~%~%a~%b"))
  (markdown-test-is "<table><thead><tr><th>A</th><th class=\"align-right\">B</th></tr></thead><tbody><tr><td><code>a|b</code></td><td class=\"align-right\">2</td></tr></tbody></table>"
                    (format nil "| A | B |~%|---|--:|~%| `a|b` | 2 |")))

(define-test markdown-inlines
  :parent markdown
  (markdown-test-is "<p><strong>a <em>b</em> c</strong> <em>c</em> <em>d</em></p>"
                    "**a *b* c** *c* _d_")
  (markdown-test-is "<p>snake_case and 2 * 3 &lt; 4 &amp; \\ftype &lt;parent-id&gt;</p>"
                    "snake_case and 2 * 3 < 4 & \\ftype <parent-id>")
  (markdown-test-is "<p><code>a `b` c</code> <code>x</code></p>"
                    "`` a `b` c `` `x`")
  ;; A single delimiter is not closed by half of a strong one.
  (markdown-test-is "<p><em>a <strong>b</strong> c</em></p>" "*a **b** c*")
  (markdown-test-is "<p><em>a <strong>b</strong> c</em></p>" "_a __b__ c_")
  (markdown-test-is "<p><strong>a</strong> <em>b</em></p>" "**a** *b*")
  (markdown-test-is "<p>a<br>b</p>" (format nil "a  ~%b"))
  (markdown-test-is "<p>*not* `this section'</p>" "\\*not\\* `this section'")
  (markdown-test-is "<p><a href=\"https://x.org/\">see <code>y</code></a> [z]</p>"
                    "[see `y`](https://x.org/) [z]"))

(define-test markdown-code
  :parent markdown
  (let ((html:*markdown-code-renderer* 'html::markdown-plain-code))
    (markdown-test-is "<pre class=\"code-block\"><code class=\"language-lisp\">(a &lt; b)
  c</code></pre>"
                      (format nil "```lisp~%(a < b)~%  c~%```"))
    (markdown-test-is "<pre class=\"code-block\"><code class=\"language-lisp-repl\"><span class=\"repl-prompt\">CL-USER&gt;</span> (f 1)
<span class=\"tok-result\">2</span></code></pre>"
                      (format nil "```lisp-repl~%CL-USER> (f 1)~%2~%```")))
  ;; By default Lisp goes through the highlighter, other languages do not.
  (true (search "<span class=\"tok-paren\">(</span>"
                (markdown-test-html (format nil "```lisp~%(a b)~%```"))))
  (false (search "tok-" (markdown-test-html (format nil "```sh~%(a b)~%```"))))
  ;; The renderer is the seam of the highlighter.
  (let ((html:*markdown-code-renderer*
          (lambda (emitter text info)
            (html:emit-element emitter :b '() (format nil "~A:~A" info text)))))
    (markdown-test-is "<pre class=\"code-block\"><code class=\"language-lisp\"><b>lisp:x</b></code></pre>"
                      (format nil "```lisp~%x~%```"))
    (markdown-test-is "<pre class=\"code-block\"><code class=\"language-lisp-repl\"><span class=\"repl-prompt\">CL-USER&gt;</span> <b>lisp:(f)</b><span class=\"tok-result\">ok</span></code></pre>"
                      (format nil "```lisp-repl~%CL-USER> (f)~%ok~%```"))
    ;; An indented line after input goes on with its form: input, not a result.
    (markdown-test-is "<pre class=\"code-block\"><code class=\"language-lisp-repl\"><span class=\"repl-prompt\">CL-USER&gt;</span> <b>lisp:(f</b><b>lisp:  1)</b><span class=\"tok-result\">2</span></code></pre>"
                      (format nil "```lisp-repl~%CL-USER> (f~%  1)~%2~%```"))))

(define-test markdown-errors
  :parent markdown
  (is string= "t.md:3: unsupported: raw HTML" (markdown-test-error (format nil "a~%~%<div>")))
  (is string= "t.md:1: unsupported: thematic break or setext heading"
      (markdown-test-error "---"))
  (is string= "t.md:2: unsupported: thematic break or setext heading"
      (markdown-test-error (format nil "Title~%==="))
      "setext")
  (is string= "t.md:1: unsupported: indented code block" (markdown-test-error "    code"))
  (is string= "t.md:3: unsupported: image" (markdown-test-error (format nil "x~%~%![a](b.png)")))
  (is string= "t.md:2: unterminated fenced block" (markdown-test-error (format nil "x~%```lisp~%a")))
  (is string= "t.md:1: unsupported: reference link" (markdown-test-error "[a][b]"))
  (is string= "t.md:1: unsupported: link reference definition" (markdown-test-error "[a]: b"))
  (is string= "t.md:3: table row of 1 cells under a header of 2"
      (markdown-test-error (format nil "|a|b|~%|-|-|~%|c|")))
  (is eq nil (markdown-test-error "plain *text*")))

(define-test markdown-headings
  :parent markdown
  (is equal '((1 "t" "T") (2 "a-b" "A b") (3 "a-b-2" "A b"))
      (html:markdown-document-headings
       (html:read-markdown (format nil "# T~%## A `b`~%### A b~%- # not a page heading")))))

(define-test docs-links
  :parent markdown
  (flet ((resolve (href source)
           (html:docs-resolve-href href source (html:make-page "guide/lisp.html" :guide)
                                    (html:make-site nil :page-map nil :commit "abc123"))))
    (is string= "lisp.html" (resolve "lisp.md" "docs/guide/overview.md"))
    (is string= "model-reference.html#x" (resolve "model-reference.md#x" "docs/consuming.md"))
    (is string= "model-reference.html" (resolve "../model-reference.md" "docs/guide/json.md"))
    (is string= "https://github.com/can3p/cl-ansi-spec/blob/abc123/src/html/emit.lisp"
        (resolve "../../src/html/emit.lisp" "docs/guide/json.md"))
    (is string= "https://example.org/a" (resolve "https://example.org/a" "docs/guide/json.md"))
    (is string= "#top" (resolve "#top" "docs/guide/json.md"))
    (is string= "https://github.com/can3p/cl-ansi-spec" (resolve "../.." "docs/guide/json.md"))
    (is string= "https://github.com/can3p/cl-ansi-spec" (resolve "./" "README.md"))
    (is string= "https://github.com/can3p/cl-ansi-spec#a" (resolve ".#a" "README.md"))
    (fail (resolve "../../../x" "docs/guide/json.md") 'html:site-error)))

(define-test markdown-list-lines
  :parent markdown
  :description "The blank lines inside a list item keep their line numbers."
  (is string= "t.md:5: unsupported: raw HTML"
      (markdown-test-error (format nil "- a~%~%  b~%~%  <div>"))))

(define-test docs-registered-in-subset
  :parent markdown
  :description "Every registered document is in the subset, and its first heading is its title."
  (loop for (key . plist) in html:*guide-pages*
        do (let ((document (html:guide-document plist)))
             (is equal (getf plist :title) (third (first (html:markdown-document-headings document)))
                 "~A" key)
             (is = 1 (first (first (html:markdown-document-headings document))))
             (let ((ids (mapcar #'second (html:markdown-document-headings document))))
               (is = (length ids) (length (remove-duplicates ids :test #'string=)))))))

(define-test docs-pages
  :parent markdown
  :description "The documentation pages and data.html, written through the shell."
  (let* ((site (shell-test-site))
         (guide (shell-test-page-text site "guide/overview.html"))
         (lisp (shell-test-page-text site "guide/lisp.html"))
         (data (shell-test-page-text site "data.html")))
    (true (shell-test-contains guide
                               "<body class=\"page-guide layout-doc\">"
                               "<a href=\"../data.html\">Data</a>"
                               "<a href=\"overview.html\" aria-current=\"page\">What this site is</a>"
                               "<h1 id=\"what-this-site-is\">What this site is</h1>"
                               "<a href=\"lisp.html\">Use it from Common Lisp</a>"
                               "<a href=\"overview.html\" aria-current=\"page\">Guides</a>"
                               "<aside class=\"rail\""))
    ;; Another guide is a page of the Guides section, not its link's page.
    (true (shell-test-contains lisp "<a href=\"overview.html\" aria-current=\"true\">Guides</a>"))
    (false (search "aria-current=\"page\">Guides" lisp))
    (true (shell-test-contains lisp "<pre class=\"code-block\"><code class=\"language-lisp-repl\">"
                               "<span class=\"repl-prompt\">CL-USER&gt;</span>"))
    (true (shell-test-contains data "<body class=\"page-data layout-text\">"
                               "<h2>The whole export</h2>" "<h2>The patches</h2>"
                               "aria-current=\"page\">Data</a>"))
    ;; Without data/ written, no table of files.
    (false (search "<table" data))))
