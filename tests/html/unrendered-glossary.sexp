;;;; tests/html/unrendered-glossary.sexp
;;;;
;;;; The node kinds of the glossary area that have no renderer yet: a ratchet
;;;; (docs/site.md, "Renderers").  It only shrinks: a kind that gains a
;;;; renderer leaves it, and no kind may join it.

(:glossary-group
 :glossary-entry
 :glossary-sense
 :glossary-example
 :stress)
