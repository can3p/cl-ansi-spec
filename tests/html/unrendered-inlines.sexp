;;;; tests/html/unrendered-inlines.sexp
;;;;
;;;; The node kinds of the inlines area that have no renderer yet: a ratchet
;;;; (docs/site.md, "Renderers").  It only shrinks: a kind that gains a
;;;; renderer leaves it, and no kind may join it.

(:term-ref
 :operator-ref
 :section-ref
 :figure-ref
 :this-section
 :next-figure
 :param
 :metavariable
 :format-directive
 :lambda-list-keyword
 :code
 :emphasis
 :strong
 :evaluates-to
 :may-evaluate-to
 :does-not-evaluate-to
 :equivalent
 :output
 :input
 :citation
 :index-entry
 :issue-start
 :issue-end)
