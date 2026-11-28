;;;; tests/html/site-names.lisp
;;;;
;;;; The site names and the page map of the whole model, built once here
;;;; and dropped at the end (the job runs the fixtures keep are forgotten
;;;; first, for the heap): every id's site name decodes to it and no two
;;;; ids of one target kind share a name, even ignoring case; every page
;;;; path is unique; every resolved reference has a place to link to.

(in-package #:cl-ansi-spec/tests)

(define-test site-names
  :parent html
  :description "Site names and the page map of the whole model.")

(defparameter *site-names-duplicate-fragments* 0
  "The nodes of the whole model whose fragment repeats one of their page
(two nodes of one target kind sharing an id): pinned, it only shrinks.")

(defun site-names-target-fields (kind)
  "The fields of the node kind KIND that hold a target."
  (remove-if-not (lambda (field)
                   (let ((type (model:field-type field)))
                     (and (consp type) (eq (first type) :target))))
                 (model:node-fields kind)))

(define-test site-names-whole-model
  :parent site-names
  (model:forget-job-runs)
  (let* ((document (model:build-document))
         (map (html:build-page-map document))
         (from (html:find-page map :document))
         (kinds (mapcar (lambda (declaration)
                          (cons (model:target-kind-node declaration)
                                (model:definition-name declaration)))
                        (model:target-kinds)))
         (ids (make-hash-table))
         (unplaced '()) (duplicates 0) (targets 0))
    (model:walk-nodes
     (lambda (node)
       (let ((kind (cdr (assoc (model:node-kind node) kinds))))
         (when kind
           (push (model:node-field-value node :id) (gethash kind ids))))
       (when (html:fragment-duplicate-p node map)
         (incf duplicates))
       (dolist (field (site-names-target-fields (model:node-kind node)))
         (let ((target (model:node-field-value node field)))
           (when target
             (incf targets)
             (unless (html:href-to target from)
               (push target unplaced))))))
     document)
    (true (plusp targets))
    (is equal '() unplaced "Resolved references without a place on the site.")
    (is = *site-names-duplicate-fragments* duplicates)
    (loop for kind being the hash-keys of ids using (hash-value list)
          do (let ((distinct (remove-duplicates list :test #'string=)))
               (is equal '() (remove-if (lambda (id) (string= id (html:site-name-id (html:site-name id))))
                                        distinct)
                   "Ids of ~(~A~) whose site name does not decode to them." kind)
               (is = (length distinct)
                   (length (remove-duplicates (mapcar #'html:site-name distinct) :test #'string-equal))
                   "Ids of ~(~A~) whose site names differ only by case." kind)))))
