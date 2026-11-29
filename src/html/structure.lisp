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
after, rel=prev and rel=next, as two cards, when it has any."
  (multiple-value-bind (before after)
      (structure-neighbours (page-node page) (page-map-document (page-map page)))
    (when (or before after)
      (with-element (emitter :nav :class "siblings")
        (flet ((card (node rel label arrow-before arrow-after)
                 (when node
                   (with-element (emitter :a :rel rel :href (href-to node page))
                     (emit-element emitter :span '(:class "sibling-direction")
                                   (format nil "~@[~A ~]~A~@[ ~A~]" arrow-before label arrow-after))
                     (emit-element emitter :span '(:class "sibling-title")
                                   (page-title (page-of node (page-map page))))))))
          (card before "prev" (navigation-label :previous) "←" nil)
          (card after "next" (navigation-label :next) nil "→"))))))

;;; Where a node is: its chapter, its dictionary section

(defvar *structure-places* (make-hash-table :test 'eq :weakness :key :synchronized t)
  "For each document, the pair of tables STRUCTURE-PLACES builds.")

(defun structure-places (document)
  "Two tables of DOCUMENT, built once: from each section and dictionary
entry to the chapter it is in, and from each dictionary entry to the
section it is a child of."
  (or (gethash document *structure-places*)
      (setf (gethash document *structure-places*)
            (let ((chapters (make-hash-table :test 'eq))
                  (parents (make-hash-table :test 'eq)))
              (model:walk-nodes
               (lambda (node)
                 (when (eq (node-kind node) :chapter)
                   (model:walk-nodes
                    (lambda (inner)
                      (setf (gethash inner chapters) node)
                      (when (eq (node-kind inner) :section)
                        (dolist (child (node-field-value inner :children))
                          (when (and (typep child 'node) (eq (node-kind child) :dictionary-entry))
                            (setf (gethash child parents) inner)))))
                    (node-field-value node :children))))
               document)
              (cons chapters parents)))))

(defun structure-chapter-of (node document)
  "The chapter NODE is in or is, else NIL."
  (if (eq (node-kind node) :chapter)
      node
      (values (gethash node (car (structure-places document))))))

(defun structure-parent-section (entry document)
  "The section ENTRY is a child of, else NIL."
  (values (gethash entry (cdr (structure-places document)))))

(defun structure-level-one-sections (chapter)
  "The sections of level 1 among the children of CHAPTER."
  (remove-if-not (lambda (child) (and (typep child 'node) (eq (node-kind child) :section)
                                      (eql 1 (node-field-value child :level))))
                 (node-field-value chapter :children)))

;;; The sidebar, the rail and the breadcrumbs of the documentation layout

(defun structure-numbered-title (node)
  "The number and the title of NODE as plain text."
  (format nil "~@[~A ~]~A" (node-field-value node :number) (plain-text (node-field-value node :title))))

(defun structure-sidebar-link (node page emitter &key current text class)
  "Write a link to NODE in the sidebar, marked the current page when
CURRENT; its words are TEXT or the node's number and title."
  (emit-element emitter :a (list :href (href-to node page) :class class
                                 :aria-current (and current "page"))
                (or text (structure-numbered-title node))))

(defun structure-sidebar (page emitter)
  "Write the sidebar of PAGE: its chapter's heading, the chapter's
sections and, for each dictionary section, its entries, the page's own
node marked as the current page."
  (let* ((document (page-map-document (page-map page)))
         (node (page-node page))
         (chapter (structure-chapter-of node document)))
    (when chapter
      (emit-element emitter :p '(:class "sidebar-heading") (structure-numbered-title chapter))
      (with-element (emitter :ul :class "sidebar-list")
        (with-element (emitter :li)
          (structure-sidebar-link chapter page emitter :current (eq chapter node)
                                  :text (navigation-label :contents)))
        (dolist (section (structure-level-one-sections chapter))
          (unless (node-field-value section :dictionary)
            (with-element (emitter :li)
              (structure-sidebar-link section page emitter :current (eq section node))))))
      (dolist (section (structure-level-one-sections chapter))
        (when (node-field-value section :dictionary)
          (with-element (emitter :p :class "sidebar-heading")
            (structure-sidebar-link section page emitter :current (eq section node)))
          (with-element (emitter :ul :class "sidebar-entries")
            (dolist (child (node-field-value section :children))
              (when (and (typep child 'node) (eq (node-kind child) :dictionary-entry))
                (with-element (emitter :li)
                  (structure-sidebar-link
                   child page emitter :current (eq child node) :class "entry-link"
                   :text (format nil "~{~A~^, ~}" (node-field-value child :names)))))))))))
  (values))

(defun structure-rail-links (items emitter)
  "Write the rail's list of links: each of ITEMS is (HREF . TEXT)."
  (with-element (emitter :ul :class "rail-list")
    (loop for (href . text) in items
          do (with-element (emitter :li)
               (emit-element emitter :a (list :href href) text)))))

(defun structure-rail (page emitter)
  "Write the rail of a chapter or section PAGE: links to its sections;
nothing when it has none."
  (let ((sections (let ((node (page-node page)))
                    (if (eq (node-kind node) :chapter)
                        (structure-level-one-sections node)
                        (structure-subsections node)))))
    (when sections
      (emit-element emitter :p '(:class "rail-heading") (navigation-label :on-this-page))
      (structure-rail-links (loop for section in sections
                                  collect (cons (href-to section page)
                                                (structure-numbered-title section)))
                            emitter))))

(defun structure-breadcrumbs (page emitter)
  "Write the breadcrumbs of PAGE: the standard, its chapter and, for an
entry, the dictionary section it is in; each a link."
  (let* ((document (page-map-document (page-map page)))
         (node (page-node page))
         (chapter (structure-chapter-of node document))
         (parent (and (eq (node-kind node) :dictionary-entry)
                      (structure-parent-section node document))))
    (with-element (emitter :nav :class "breadcrumbs" :aria-label (navigation-label :breadcrumb))
      (with-element (emitter :ol)
        (with-element (emitter :li)
          (emit-element emitter :a (list :href (href-to (find-page (page-map page) :document) page))
                        (navigation-label :standard)))
        (dolist (ancestor (list (and (not (eq chapter node)) chapter)
                                (and parent (not (eq parent chapter)) parent)))
          (when ancestor
            (with-element (emitter :li)
              (emit-element emitter :a (list :href (href-to ancestor page))
                            (structure-numbered-title ancestor)))))))))

;;; Renderers

(defun structure-kind-counts (document kinds)
  "The number of nodes of each of KINDS in DOCUMENT, a list in the order of KINDS."
  (let ((counts (make-list (length kinds) :initial-element 0)))
    (model:walk-nodes (lambda (node)
                        (let ((position (position (node-kind node) kinds)))
                          (when position (incf (nth position counts)))))
                      document)
    counts))

(defun structure-hero-card (node emitter)
  "Write the card of the hero: what the model of NODE, the document, holds,
a count for each of *HOME-COUNTS*."
  (with-element (emitter :div :class "hero-card")
    (emit-element emitter :p '(:class "hero-card-title") (home-text :model))
    (with-element (emitter :dl :class "hero-counts")
      (loop for (kind . label) in *home-counts*
            for count in (structure-kind-counts node (mapcar #'car *home-counts*))
            do (with-element (emitter :div)
                 (emit-element emitter :dt '() label)
                 (emit-element emitter :dd '() (format nil "~:D" count)))))))

(defun structure-data-href (emitter)
  "The link of the hero's data button: the data page, which the page map
always has (the files under data/ may not be written)."
  (let ((page (emitter-page emitter)))
    (href-to (find-page (page-map page) :data) page)))

(defun structure-hero (node emitter)
  "Write the hero of the home page: the revision, the headline, the lede,
the two buttons and the card of what the model holds."
  (let* ((site (emitter-site emitter))
         (commit (and site (site-commit site))))
    (with-element (emitter :header :class "hero")
      (with-element (emitter :div :class "hero-copy")
        (emit-element emitter :p '(:class "hero-badge")
                      (format nil "dpANS3 · ~A ~A~@[ · ~A ~A~]" (navigation-label :revision)
                              (node-field-value node :version)
                              (and commit (navigation-label :commit))
                              (and commit (subseq commit 0 (min 12 (length commit))))))
        (emit-element emitter :h1 '() (home-text :headline))
        (emit-element emitter :p '(:class "hero-lede") (home-text :lede))
        (with-element (emitter :p :class "hero-actions")
          (emit-element emitter :a (list :class "button button-primary" :href "#chapters")
                        (home-text :read))
          (emit-element emitter :a (list :class "button"
                                         :href (structure-data-href emitter))
                        (home-text :data))))
      (structure-hero-card node emitter))))

(defun structure-chapter-grid (chapters emitter)
  "Write the grid of links to CHAPTERS, number and title."
  (with-element (emitter :section :class "home-chapters" :id "chapters")
    (with-element (emitter :div :class "home-heading")
      (emit-element emitter :h2 '() (home-text :chapters))
      (emit-element emitter :p '() (home-text :chapters-note)))
    (with-element (emitter :ol :class "chapter-grid")
      (dolist (chapter chapters)
        (with-element (emitter :li)
          (with-element (emitter :a :href (href-to chapter (emitter-page emitter)))
            (emit-element emitter :span '(:class "number") (node-field-value chapter :number))
            (with-element (emitter :span :class "title")
              (render-field chapter :title emitter))))))))

(define-renderer :document (node emitter)
  (with-element (emitter :article :class "standard")
    (structure-hero node emitter)
    (structure-chapter-grid (remove-if-not (lambda (chapter) (node-field-value chapter :number))
                                           (node-field-value node :chapters))
                            emitter)
    (with-element (emitter :section :class "home-contents")
      (with-element (emitter :nav :class "toc")
        (emit-element emitter :h2 '() (home-text :contents))
        (structure-contents (append (node-field-value node :front-matter)
                                    (node-field-value node :chapters))
                            emitter)))
    (let ((cover (node-field-value node :cover)))
      (when cover
        (with-element (emitter :div :class "cover")
          (render cover emitter))))))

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

(defun structure-doc-page (page emitter)
  "Write PAGE, a chapter or section, in the documentation layout:
breadcrumbs, the node, the cards to its siblings."
  (with-doc-layout (emitter :sidebar (structure-sidebar page emitter)
                            :rail (structure-rail page emitter))
    (structure-breadcrumbs page emitter)
    (render (page-node page) emitter)
    (structure-sibling-links page emitter)))

(define-page-kind :chapter (page emitter)
  (structure-doc-page page emitter))

(define-page-kind :section (page emitter)
  (structure-doc-page page emitter))
