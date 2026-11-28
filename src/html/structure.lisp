;;;; src/html/structure.lisp
;;;;
;;;; The structure area (docs/site.md, "Structure and entries"): the
;;;; renderers of the document, chapters and sections, with their
;;;; headings and numbers and their contents tables, the previous and next
;;;; links between sibling pages, and the page kinds of the document, the
;;;; chapters and the sections of level 1.

(in-package #:cl-ansi-spec/html)

;;; Headings

(defun structure-heading (emitter level node)
  "Write the heading of NODE (a chapter or section) at LEVEL (1-6): its
number, when it has one, then its title."
  (let ((tag (ecase level (1 :h1) (2 :h2) (3 :h3) (4 :h4) (5 :h5) (6 :h6)))
        (number (node-field-value node :number)))
    (with-element (emitter tag)
      (when number
        (emit-element emitter :span '(:class "number") number)
        (emit-text emitter " "))
      (with-element (emitter :span :class "title")
        (render-field node :title emitter)))))

;;; Contents tables

(defun structure-contents-link (node emitter)
  "Write the link to NODE (a chapter or section), its number and title."
  (with-element (emitter :a :href (href-to node (emitter-page emitter)))
    (let ((number (node-field-value node :number)))
      (when number
        (emit-element emitter :span '(:class "number") number)
        (emit-text emitter " ")))
    (with-element (emitter :span :class "title")
      (render-field node :title emitter))))

(defun structure-subsections (node)
  "The sections among the children of NODE."
  (remove-if-not (lambda (child) (and (typep child 'node) (eq (node-kind child) :section)))
                 (node-field-value node :children)))

(defun structure-contents (nodes emitter &key (depth 1))
  "Write the contents table of NODES (chapters or sections): a list of
links, each followed by the table of its own sections down to DEPTH
more levels."
  (when nodes
    (with-element (emitter :ol :class "contents")
      (dolist (node nodes)
        (with-element (emitter :li)
          (structure-contents-link node emitter)
          (when (plusp depth)
            (structure-contents (structure-subsections node) emitter :depth (1- depth))))))))

(defun structure-entry-list (entries emitter)
  "Write the list of links to the dictionary ENTRIES: their names and the
label of their kind."
  (with-element (emitter :ul :class "entry-list")
    (dolist (entry entries)
      (with-element (emitter :li)
        (with-element (emitter :a :href (href-to entry (emitter-page emitter)))
          (emit-text emitter (format nil "~{~A~^, ~}" (node-field-value entry :names))))
        (let ((kind (node-field-value entry :entry-kind)))
          (when kind
            (emit-text emitter " ")
            (emit-element emitter :span '(:class "entry-kind") (entry-kind-label kind))))))))

(defun structure-own-page (item emitter)
  "The page of ITEM when it is a node with a page of its own other than
the one EMITTER writes (a glossary group on the glossary's section), else NIL."
  (and (typep item 'node)
       (let ((page (page-of item (page-map (emitter-page emitter)))))
         (and page (eq (page-node page) item) (not (eq page (emitter-page emitter)))
              page))))

(defun structure-page-list (pages emitter)
  "Write the list of links to PAGES, each named by its title."
  (with-element (emitter :ul :class "page-list")
    (dolist (page pages)
      (with-element (emitter :li)
        (emit-element emitter :a (list :href (href-to page (emitter-page emitter)))
                      (page-title page))))))

(defun structure-render-children (children emitter)
  "Render CHILDREN, the blocks and sections of a section: a run of
dictionary entries as one list of links (each entry has its page), a run
of other nodes with a page of their own as one list of links to those
pages, the rest by its renderer."
  (flet ((entry-p (item) (and (typep item 'node) (eq (node-kind item) :dictionary-entry)))
         (paged-p (item) (structure-own-page item emitter)))
    (loop while children
          do (cond ((entry-p (first children))
                    (structure-entry-list (loop while (and children (entry-p (first children)))
                                                collect (pop children))
                                          emitter))
                   ((paged-p (first children))
                    (structure-page-list (loop for page = (and children (paged-p (first children)))
                                               while page
                                               do (pop children)
                                               collect page)
                                         emitter))
                   (t (render (pop children) emitter))))))

;;; Previous and next

(defvar *structure-siblings* (make-hash-table :test 'eq :weakness :key :synchronized t)
  "For each document, a table from each chapter, section of level 1 and
dictionary entry to the list of its siblings of its kind, in order.")

(defun structure-sibling-table (document)
  "The sibling table of DOCUMENT, built once."
  (or (gethash document *structure-siblings*)
      (setf (gethash document *structure-siblings*)
            (let ((table (make-hash-table :test 'eq)))
              (flet ((group (nodes)
                       (dolist (node nodes) (setf (gethash node table) nodes))))
                (group (append (node-field-value document :front-matter)
                               (node-field-value document :chapters)))
                (model:walk-nodes
                 (lambda (node)
                   (case (node-kind node)
                     (:chapter
                      (group (remove-if-not (lambda (child)
                                              (and (typep child 'node)
                                                   (eq (node-kind child) :section)
                                                   (eql 1 (node-field-value child :level))))
                                            (node-field-value node :children))))
                     (:section
                      (group (remove-if-not (lambda (child)
                                              (and (typep child 'node)
                                                   (eq (node-kind child) :dictionary-entry)))
                                            (node-field-value node :children))))))
                 document))
              table))))

(defun structure-neighbours (node document)
  "The siblings before and after NODE, as two values (either NIL)."
  (let* ((siblings (gethash node (structure-sibling-table document)))
         (tail (member node siblings)))
    (values (let ((position (position node siblings)))
              (and position (plusp position) (nth (1- position) siblings)))
            (second tail))))

(defun structure-sibling-links (page emitter)
  "Write the navigation from PAGE to the pages of its siblings before and
after, rel=prev and rel=next, when it has any."
  (multiple-value-bind (before after)
      (structure-neighbours (page-node page) (page-map-document (page-map page)))
    (when (or before after)
      (with-element (emitter :nav :class "siblings")
        (flet ((link (node rel arrow)
                 (when node
                   (with-element (emitter :a :rel rel :href (href-to node page))
                     (emit-text emitter arrow)
                     (emit-text emitter (page-title (page-of node (page-map page))))))))
          (link before "prev" "← ")
          (link after "next" "→ "))))))

;;; Renderers

(define-renderer :document (node emitter)
  (with-element (emitter :article :class "standard")
    (emit-element emitter :h1 '() *site-title*)
    (let ((cover (node-field-value node :cover)))
      (when cover
        (with-element (emitter :div :class "cover")
          (render cover emitter))))
    (with-element (emitter :nav :class "toc")
      (emit-element emitter :h2 '() (navigation-label :contents))
      (structure-contents (append (node-field-value node :front-matter)
                                  (node-field-value node :chapters))
                          emitter))))

(define-renderer :chapter (node emitter)
  (let ((attributes (placed-attributes node emitter))
        (children (node-field-value node :children)))
    (with-element (emitter :article :class "chapter" :id (getf attributes :id)
                                    :data-src (getf attributes :data-src))
      (structure-heading emitter 1 node)
      (let ((sections '()))
        (dolist (child children)
          (if (and (typep child 'node) (eq (node-kind child) :section))
              (push child sections)
              (render child emitter)))
        (when sections
          (with-element (emitter :nav :class "toc")
            (structure-contents (nreverse sections) emitter :depth 0)))))))

(define-renderer :section (node emitter)
  (let ((attributes (placed-attributes node emitter))
        (level (node-field-value node :level))
        (subsections (structure-subsections node)))
    (with-element (emitter :section :class (list "section" (format nil "level-~D" level)
                                                 (and (node-field-value node :dictionary)
                                                      "dictionary"))
                                    :id (getf attributes :id)
                                    :data-src (getf attributes :data-src))
      (structure-heading emitter (min level 6) node)
      (when (and subsections (eq (page-node (emitter-page emitter)) node))
        (with-element (emitter :nav :class "toc")
          (structure-contents subsections emitter :depth 3)))
      (structure-render-children (node-field-value node :children) emitter))))

;;; Page kinds

(define-page-kind :document (page emitter)
  (render (page-node page) emitter))

(define-page-kind :chapter (page emitter)
  (render (page-node page) emitter)
  (structure-sibling-links page emitter))

(define-page-kind :section (page emitter)
  (render (page-node page) emitter)
  (structure-sibling-links page emitter))
