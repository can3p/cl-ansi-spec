;;;; tests/html/unrendered-math.sexp
;;;;
;;;; The node kinds of the math area that have no renderer yet: a ratchet
;;;; (docs/site.md, "Renderers").  It only shrinks: a kind that gains a
;;;; renderer leaves it, and no kind may join it.

(:math
 :math-noad
 :math-char
 :math-fraction
 :math-delimiter
 :math-style-change
 :math-choice)
