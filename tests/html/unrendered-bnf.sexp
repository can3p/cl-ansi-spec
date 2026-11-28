;;;; tests/html/unrendered-bnf.sexp
;;;;
;;;; The node kinds of the bnf area that have no renderer yet: a ratchet
;;;; (docs/site.md, "Renderers").  It only shrinks: a kind that gains a
;;;; renderer leaves it, and no kind may join it.

(:bnf-rule
 :bnf-break
 :bnf-optional
 :bnf-zero-or-more
 :bnf-one-or-more
 :bnf-repeat-previous
 :bnf-group
 :bnf-parenthesized
 :bnf-bracketed
 :bnf-interleave
 :bnf-required
 :bnf-indirection
 :bnf-caret
 :angle-name)
