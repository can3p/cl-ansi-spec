;;;; src/html/tables.lisp
;;;;
;;;; The renderers of the tables area (docs/site.md, "Blocks"): tables
;;;; and figures (caption, number, fragment).

(in-package #:cl-ansi-spec/html)

(defparameter *table-figure-label* "Figure"
  "The word before a figure's number in its caption.")

(defvar *table-header-row-p* nil
  "True while the cells of a row of column headings are rendered.")

(define-renderer :cell (node emitter)
  (let ((columns (node-field-value node :columns)))
    (if *table-header-row-p*
        (with-element (emitter :th :scope "col" :colspan columns)
          (render-field node :content emitter))
        (with-element (emitter :td :colspan columns)
          (render-field node :content emitter)))))

(define-renderer :row (node emitter)
  (let ((*table-header-row-p* (and (node-field-value node :header) t)))
    (with-element (emitter :tr)
      (render-field node :cells emitter))))

(define-renderer :table (node emitter)
  ;; The row of column headings, which the model puts first, goes into a
  ;; thead, the rest into a tbody.
  (let* ((rows (node-field-value node :rows))
         (heading (loop for row in rows
                        while (node-field-value row :header)
                        collect row))
         (body (nthcdr (length heading) rows)))
    (with-element (emitter :table :class "table")
      (when heading
        (with-element (emitter :thead)
          (render heading emitter)))
      (with-element (emitter :tbody)
        (render body emitter)))))

(define-renderer :figure (node emitter)
  (let ((attributes (placed-attributes node emitter)))
    (with-element (emitter :figure :class "figure"
                                   :id (getf attributes :id)
                                   :data-src (getf attributes :data-src))
      (render-field node :content emitter)
      (with-element (emitter :figcaption)
        (emit-element emitter :span '(:class "figure-number")
                      (format nil "~A ~A." *table-figure-label* (node-field-value node :number)))
        (when (node-field-value node :caption)
          (emit-text emitter " ")
          (render-field node :caption emitter))))))
