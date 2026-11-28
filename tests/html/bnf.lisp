;;;; tests/html/bnf.lisp
;;;;
;;;; Tests of the BNF renderers (src/html/bnf.lisp), on hand-made nodes; the
;;;; nodes built from the spec are in blocks.lisp.

(in-package #:cl-ansi-spec/tests)

(define-test blocks-bnf
  :parent blocks
  :description "Every notation of syntax, with the glyphs the model leaves
to the renderer; a group writes none, its braces are in its content."
  (multiple-value-bind (out problems)
      (blocks-test-html
       (blocks-test-node
        :bnf-rule :name "r"
        :definition (list (blocks-test-node :bnf-optional :content '("a"))
                          (blocks-test-node :bnf-break)
                          (blocks-test-node :bnf-zero-or-more
                                            :content (list (blocks-test-node :bnf-group :content '("g"))))
                          (blocks-test-node :bnf-one-or-more :content '("b"))
                          (blocks-test-node :bnf-repeat-previous)
                          (blocks-test-node :bnf-parenthesized :content '("p"))
                          (blocks-test-node :bnf-indirection :name "q")
                          (blocks-test-node :bnf-caret)
                          (blocks-test-node :angle-name :content '("Newline"))
                          (blocks-test-node :bnf-interleave
                                            :content (list (blocks-test-node :bnf-required :content '("z"))))
                          (blocks-test-node :bnf-bracketed :content '("k")))))
    (is string= (format nil "<div class=\"bnf-rule\"><span class=\"bnf-name\">r</span> ::= ~
                             <span class=\"bnf-definition\"><span class=\"bnf bnf-optional\">[a]</span><br>~
                             <span class=\"bnf bnf-zero-or-more\"><span class=\"bnf bnf-group\">g</span>*</span>~
                             <span class=\"bnf bnf-one-or-more\">b<sup>+</sup></span>~
                             <sup class=\"bnf bnf-repeat-previous\">+</sup>~
                             <span class=\"bnf bnf-parenthesized\">(p)</span>~
                             <span class=\"bnf bnf-indirection\">~A<span class=\"param\">q</span></span>~
                             <span class=\"bnf bnf-caret\">^</span>~
                             <span class=\"angle-name\">~A~A~A</span>~
                             <span class=\"bnf bnf-interleave\"><span class=\"bnf bnf-required\">~
                             z<sup>1</sup></span></span>~
                             <code class=\"bnf bnf-bracketed\">[k]</code></span></div>~%"
                        (code-char #x2193) (code-char #x27E8) "Newline" (code-char #x27E9))
        out)
    (is equal '() problems)))

