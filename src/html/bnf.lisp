;;;; src/html/bnf.lisp
;;;;
;;;; The renderers of the bnf area (docs/site.md, "Blocks"): BNF rules
;;;; and the notation of syntax.  The glyphs the sources' macros typeset
;;;; are not in the model; each renderer writes its own, in a span whose
;;;; class names the notation, so that nothing is lost to a reader that
;;;; sees no stylesheet.

(in-package #:cl-ansi-spec/html)

(defun bnf-render-delimited (node emitter class open close &optional (tag :span))
  "Write NODE's content between the glyphs OPEN and CLOSE, in an element
TAG of classes \"bnf\" and CLASS."
  (with-element (emitter tag :class (list "bnf" class))
    (emit-text emitter open)
    (render-field node :content emitter)
    (emit-text emitter close)))

(defun bnf-render-suffixed (node emitter class suffix)
  "Write NODE's content followed by the glyph SUFFIX."
  (with-element (emitter :span :class (list "bnf" class))
    (render-field node :content emitter)
    (emit-text emitter suffix)))

(define-renderer :bnf-rule (node emitter)
  (with-element (emitter :div :class "bnf-rule")
    (emit-element emitter :span '(:class "bnf-name") (node-field-value node :name))
    (emit-text emitter " ::= ")
    (with-element (emitter :span :class "bnf-definition")
      (render-field node :definition emitter))))

(define-renderer :bnf-break (node emitter)
  (emit-void emitter :br))

(define-renderer :bnf-optional (node emitter)
  (bnf-render-delimited node emitter "bnf-optional" "[" "]"))

(define-renderer :bnf-zero-or-more (node emitter)
  (bnf-render-suffixed node emitter "bnf-zero-or-more" "*"))

(define-renderer :bnf-one-or-more (node emitter)
  ;; The plus is in the content, the superscript the sources' macro sets
  ;; as math, so none is written here.
  (with-element (emitter :span :class '("bnf" "bnf-one-or-more"))
    (render-field node :content emitter)))

(define-renderer :bnf-repeat-previous (node emitter)
  (emit-element emitter :sup '(:class ("bnf" "bnf-repeat-previous")) "+"))

(define-renderer :bnf-group (node emitter)
  ;; The braces are in the content, as the math nodes \curly sets them.
  (with-element (emitter :span :class '("bnf" "bnf-group"))
    (render-field node :content emitter)))

(define-renderer :bnf-parenthesized (node emitter)
  (bnf-render-delimited node emitter "bnf-parenthesized" "(" ")"))

(define-renderer :bnf-bracketed (node emitter)
  (bnf-render-delimited node emitter "bnf-bracketed" "[" "]" :code))

(define-renderer :bnf-interleave (node emitter)
  ;; The content holds the double brackets the macro draws, as math
  ;; nodes, so none is written here.
  (with-element (emitter :span :class '("bnf" "bnf-interleave"))
    (render-field node :content emitter)))

(define-renderer :bnf-required (node emitter)
  (with-element (emitter :span :class '("bnf" "bnf-required"))
    (render-field node :content emitter)
    (emit-element emitter :sup nil "1")))

(define-renderer :bnf-indirection (node emitter)
  (with-element (emitter :span :class '("bnf" "bnf-indirection"))
    (emit-text emitter (string (code-char #x2193)))
    (emit-element emitter :span '(:class "param") (node-field-value node :name))))

(define-renderer :bnf-caret (node emitter)
  (emit-element emitter :span '(:class ("bnf" "bnf-caret")) "^"))

(define-renderer :angle-name (node emitter)
  (with-element (emitter :span :class "angle-name")
    (emit-text emitter (string (code-char #x27E8)))
    (render-field node :content emitter)
    (emit-text emitter (string (code-char #x27E9)))))
