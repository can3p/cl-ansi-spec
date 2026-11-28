;;;; tests/html/unrendered-tables.sexp
;;;;
;;;; The node kinds of the tables area that have no renderer yet: a ratchet
;;;; (docs/site.md, "Renderers").  It only shrinks: a kind that gains a
;;;; renderer leaves it, and no kind may join it.

(:table
 :row
 :cell
 :figure)
