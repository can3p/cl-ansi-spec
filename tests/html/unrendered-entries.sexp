;;;; tests/html/unrendered-entries.sexp
;;;;
;;;; The node kinds of the entries area that have no renderer yet: a ratchet
;;;; (docs/site.md, "Renderers").  It only shrinks: a kind that gains a
;;;; renderer leaves it, and no kind may join it.

(:dictionary-entry
 :part
 :operator-signature
 :setf-signature
 :variable-signature
 :type-signature)
