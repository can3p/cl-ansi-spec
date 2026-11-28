;;;; tests/html/unrendered-blocks.sexp
;;;;
;;;; The node kinds of the blocks area that have no renderer yet: a ratchet
;;;; (docs/site.md, "Renderers").  It only shrinks: a kind that gains a
;;;; renderer leaves it, and no kind may join it.

(:paragraph
 :code-block
 :code-line
 :item-list
 :item
 :editor-note
 :reviewer-note)
