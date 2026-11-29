;;;; src/html/blocks.lisp
;;;;
;;;; The renderers of the blocks area (docs/site.md, "Blocks"): paragraphs,
;;;; code blocks, item lists and the hidden notes.

(in-package #:cl-ansi-spec/html)

(defparameter *block-note-labels*
  '((:editor-note . "Editor's note") (:reviewer-note . "Reviewer's note"))
  "The words that name a note kind in its summary (the sources' own
terms, \\editornote and \\reviewer).")

(define-renderer :paragraph (node emitter)
  (with-element (emitter :p)
    (render-field node :content emitter)))

;;; Code

(define-renderer :code-line (node emitter)
  (render-field node :content emitter))

(define-renderer :code-block (node emitter)
  ;; The lines exactly: one newline between two, a blank line kept as an
  ;; empty line.  Highlighted as Lisp (highlight.lisp); the state of an
  ;; open string or comment flows from line to line.
  (with-element (emitter :pre :class "code-block")
    (with-element (emitter :code)
      (let ((state nil))
        (loop for (line . more) on (node-field-value node :lines)
              do (setf state (highlight-code-line line emitter state))
                 (when more (emit-text emitter (string #\Newline))))))))

;;; Lists

(defun block-item-anchor-p (node)
  "True when NODE, a child of an item list, is not an item: an anchor or
a note standing between items."
  (not (eq (node-kind node) :item)))

(define-renderer :item (node emitter)
  (with-element (emitter :li :class "item")
    (when (node-field-value node :label)
      (with-element (emitter :span :class "item-label")
        (render-field node :label emitter)))
    (when (node-field-value node :content)
      (with-element (emitter :div :class "item-body")
        (render-field node :content emitter)))))

(define-renderer :item-list (node emitter)
  ;; A ul admits only li: what stands between items (anchors, notes)
  ;; goes into an li of its own, so that nothing is dropped.
  (with-element (emitter :ul :class "item-list")
    (dolist (child (node-field-value node :items))
      (if (block-item-anchor-p child)
          (with-element (emitter :li :class "list-anchor")
            (render child emitter))
          (render child emitter)))))

;;; Notes

(defun block-render-note (node emitter)
  "Write the note NODE: in a block context a details, closed when the
note is hidden, open when it is not; inside a paragraph, where a
details may not stand, a span marked data-hidden when hidden."
  (let* ((kind (node-kind node))
         (class (list "note" (string-downcase (symbol-name kind))))
         (label (cdr (assoc kind *block-note-labels*)))
         (hidden (node-field-value node :hidden)))
    (if (emitter-phrasing-p emitter)
        (with-element (emitter :span :class class :data-hidden (and hidden "true"))
          (emit-element emitter :span '(:class "note-label") label)
          (emit-text emitter " ")
          (render-field node :content emitter))
        (with-element (emitter :details :class class :open (not hidden))
          (emit-element emitter :summary nil label)
          (with-element (emitter :p)
            (render-field node :content emitter))))))

(define-renderer :editor-note (node emitter)
  (block-render-note node emitter))

(define-renderer :reviewer-note (node emitter)
  (block-render-note node emitter))
