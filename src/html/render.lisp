;;;; src/html/render.lisp
;;;;
;;;; The renderer table (docs/site.md, "Renderers"): one renderer per node
;;;; kind, each defined by DEFINE-RENDERER in its area's file; RENDER
;;;; writes any item of the model, a string as escaped text, a node by its
;;;; renderer or, when its kind has none, by the visible fallback, noted
;;;; as a problem of the site report.  Also the attributes every placed
;;;; node's element carries, and the plain text of inlines (titles).

(in-package #:cl-ansi-spec/html)

(defstruct (render-entry (:constructor render-make-entry (kind function file)))
  "A renderer: the node KIND it renders, its FUNCTION of a node and an
emitter, and the namestring of the source FILE that defined it."
  (kind nil :type keyword :read-only t)
  (function nil :type function :read-only t)
  (file nil :read-only t))

(defvar *renderers* (make-hash-table :test 'eq)
  "The renderers, each node kind (a keyword) to its RENDER-ENTRY.  A test
binds it to a table of its own to define renderers it then drops.")

(defun render-register (kind function file)
  "Register FUNCTION as the renderer of KIND, defined in FILE: a second
file defining one for KIND is an error (one renderer per kind), the same
file again replaces it (a reload)."
  (let ((old (gethash kind *renderers*)))
    (when (and old (not (equal (render-entry-file old) file)))
      (error "~S has a renderer in ~A already; ~A defines another."
             kind (render-entry-file old) file))
    (setf (gethash kind *renderers*) (render-make-entry kind function file))
    kind))

(defmacro define-renderer (kind (node emitter) &body body)
  "Define the renderer of the node kind KIND (a keyword): BODY writes,
with EMITTER, the node NODE.  A kind has exactly one renderer, in the
file of its area."
  (let ((file (let ((path (or *compile-file-truename* *load-truename*)))
                (and path (namestring path)))))
    `(render-register ,kind (lambda (,node ,emitter)
                              (declare (ignorable ,node ,emitter))
                              ,@body)
                      ,file)))

(defun find-renderer (kind)
  "The function that renders nodes of KIND, or NIL."
  (let ((entry (gethash kind *renderers*)))
    (and entry (render-entry-function entry))))

(defun renderer-kinds ()
  "The node kinds that have a renderer, sorted."
  (sort (loop for kind being the hash-keys of *renderers* collect kind) #'string<))

(defun unrendered-kinds (&optional area)
  "The node kinds of the registry, of AREA when given (one of *AREAS*),
that have no renderer, in declaration order."
  (loop for kind in (node-kinds)
        when (and (or (null area)
                      (eq area (definition-area (find-node-declaration kind))))
                  (not (find-renderer kind)))
          collect kind))

;;; Rendering

(defun render (item emitter)
  "Write ITEM with EMITTER: a string as escaped text, a list item by
item, a node by the renderer of its kind or, without one,
RENDER-UNRENDERED; NIL writes nothing."
  (etypecase item
    (null nil)
    (string (emit-text emitter item))
    (cons (dolist (element item) (render element emitter)))
    (node (let ((renderer (find-renderer (node-kind item))))
            (if renderer
                (funcall renderer item emitter)
                (render-unrendered item emitter)))))
  (values))

(defun render-field (node field emitter)
  "Render the value of NODE's FIELD (a field name, a keyword)."
  (render (node-field-value node field) emitter))

(defun render-child-field-p (field)
  "True when FIELD holds what a node contains (nodes or inlines), not a
property of it (a string, a number, an enum, a target)."
  (let ((type (field-type field)))
    (or (eq type :inlines) (and (consp type) (eq (first type) :node)))))

(defun render-block-kind-p (kind)
  "True when nodes of KIND are blocks and never inlines."
  (let ((categories (node-declaration-categories (find-node-declaration kind))))
    (and (member :block categories) (not (member :inline categories)))))

(defun render-span-text (node)
  "NODE's source as file:line (the patched tree's coordinates), or NIL."
  (let ((span (node-span node)))
    (and span (format nil "~A:~D" (span-file span) (span-line span)))))

(defun render-unrendered (node emitter)
  "Write NODE, whose kind has no renderer, visibly: a div (a block kind,
where a block may stand) or a span, of class unrendered, naming its kind
and holding its children rendered (a node without children: its :TEXT
or :NAME); noted as an :UNRENDERED problem,
whose fragment is the element's id."
  (let* ((kind (node-kind node))
         (tag (if (and (render-block-kind-p kind) (not (emitter-phrasing-p emitter))) :div :span))
         (fragment (note-site-problem emitter :unrendered node
                                      (format nil "No renderer for ~(~S~)." kind))))
    (with-element (emitter tag :class "unrendered" :id fragment
                               :data-kind (string-downcase (symbol-name kind))
                               :data-src (render-span-text node))
      (emit-element emitter :span '(:class "unrendered-kind") (string-downcase (symbol-name kind)))
      (if (some #'render-child-field-p (node-fields kind))
          (dolist (field (node-fields kind))
            (when (render-child-field-p field)
              (render (node-field-value node field) emitter)))
          (emit-text emitter (render-leaf-text node))))))

;;; Placed nodes

(defparameter *render-sourced-kinds* '(:section :dictionary-entry :figure :glossary-entry)
  "The node kinds whose element carries its source as data-src.")

(defun placed-attributes (node emitter)
  "The attributes of the element that renders NODE on EMITTER's page, a
plist for WITH-ELEMENT: its fragment as :ID (when it has one) and, for a
section, entry, figure or glossary entry, its source as :DATA-SRC.  A
fragment repeated on its page, or a page repeating another's name, is
noted (:DUPLICATE-FRAGMENT) here, the second with a fresh defect id as
:ID; so call it once per node, for the element that is the node."
  (let* ((map (page-map (emitter-page emitter)))
         (fragment (node-fragment node map)))
    (when (fragment-duplicate-p node map)
      (setf fragment
            (if fragment
                (note-site-problem emitter :duplicate-fragment node
                                   (format nil "Another ~(~A~) of this page has its fragment; ~
                                                it is ~A here."
                                           (symbol-name (node-kind node)) fragment)
                                   :fragment fragment)
                (note-site-problem emitter :duplicate-fragment node
                                   (format nil "Another ~(~A~) has this page's name; ~
                                                this one is at ~A."
                                           (symbol-name (node-kind node))
                                           (emitter-path emitter))))))
    (list :id fragment
          :data-src (and (member (node-kind node) *render-sourced-kinds*)
                         (render-span-text node)))))

;;; Plain text

(defun render-leaf-text (node)
  "The text of NODE's :TEXT or :NAME field, or \"\"."
  (let ((field (or (find-field (node-kind node) :text) (find-field (node-kind node) :name))))
    (let ((value (and field (node-field-value node field))))
      (if (stringp value) value ""))))

(defun plain-text (items)
  "The text of ITEMS (strings, nodes, lists), for a page's title: strings
as they are, a node by the text of its children (the fields holding
nodes or inlines) or, when they give none, its :TEXT or :NAME."
  (with-output-to-string (out)
    (labels ((walk (item)
               (etypecase item
                 (null nil)
                 (string (write-string item out))
                 (cons (mapc #'walk item))
                 (node
                  (let ((text (apply #'concatenate 'string
                                     (loop for field in (node-fields (node-kind item))
                                           when (render-child-field-p field)
                                             collect (plain-text (node-field-value item field))))))
                    (write-string (if (plusp (length text)) text (render-leaf-text item))
                                  out))))))
      (walk items))))
