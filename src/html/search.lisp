;;;; src/html/search.lisp
;;;;
;;;; Symbol search (docs/site.md, "Search"): the data of the search palette
;;;; (assets/search.js), written at the root of the site as search.json: one
;;;; record per name of a dictionary entry, per glossary term, per section
;;;; and per index term that none of those already names.

(in-package #:cl-ansi-spec/html)

(defparameter *search-index-path* "search.json"
  "The site path of the search data.")

(defparameter *search-types* '(:symbol 0 :glossary 1 :section 2 :index 3)
  "The number a record carries for its type.")

(defun search-chapter-label (document node)
  "The number and the title of the chapter NODE is in, or NIL."
  (let ((chapter (structure-chapter-of node document)))
    (and chapter (structure-numbered-title chapter))))

(defun search-root-url (node site)
  "The URL of NODE from the site's root, with its fragment, or NIL."
  (let ((root (find-page (site-page-map site) :document)))
    (and root (href-to node root))))

(defun search-node-records (site)
  "The records of the dictionary entries, glossary entries and sections
of SITE, in document order, and the index entries as (text . node)."
  (let ((document (site-document site))
        (records '())
        (index '()))
    (flet ((add (type name tag node)
             (let ((url (search-root-url node site)))
               (when (and url (plusp (length name)))
                 (push (list type name tag (search-chapter-label document node) url)
                       records)))))
      (model:walk-nodes
       (lambda (node)
         (case (node-kind node)
           (:dictionary-entry
            (let* ((kind (node-field-value node :entry-kind))
                   (label (if kind (entry-kind-label kind) "")))
              (dolist (name (node-field-value node :names))
                (add :symbol name label node))))
           (:glossary-entry
            (add :glossary (node-field-value node :term) "" node))
           (:section
            (add :section (plain-text (node-field-value node :title))
                 (or (node-field-value node :number) "") node))
           (:index-entry
            (push (cons (node-field-value node :text) node) index))))
       document))
    (values (nreverse records) (nreverse index))))

(defun search-records (site)
  "The search records of SITE, a list of (type name tag chapter url) in
document order, the symbols first, then the glossary terms, the sections
and the index terms.  TYPE is :SYMBOL (a name of a dictionary entry; TAG
its kind's label), :GLOSSARY (a term), :SECTION (its title; TAG its
number) or :INDEX (the text of an index term, at the first place the
sources index it); CHAPTER is the number and title of the chapter the
node is in, or NIL; URL is relative to the site's root.  No two records
have one type and one name (ignoring case); an index term is dropped when
another type bears its name, as the entry it indexes is found by that."
  (multiple-value-bind (records index) (search-node-records site)
    (let ((seen (make-hash-table :test 'equal))
          (named (make-hash-table :test 'equal))
          (kept '()))
      (dolist (record records)
        (destructuring-bind (type name &rest rest) record
          (declare (ignore rest))
          (let ((key (cons type (string-downcase name))))
            (unless (gethash key seen)
              (setf (gethash key seen) t
                    (gethash (string-downcase name) named) t)
              (push record kept)))))
      (let ((document (site-document site)))
        (dolist (item index)
          (destructuring-bind (text . node) item
            (let ((key (string-downcase text))
                  (url (search-root-url node site)))
              (unless (or (null url) (zerop (length text))
                          (gethash key named) (gethash (cons :index key) seen))
                (setf (gethash (cons :index key) seen) t)
                (push (list :index text "" (search-chapter-label document node) url)
                      kept))))))
      (let ((order (loop for (type) on *search-types* by #'cddr collect type)))
        (stable-sort (nreverse kept) #'<
                     :key (lambda (record) (position (first record) order)))))))

(defun search-index (site)
  "The JSON value of SITE's search data: an object with `v` (the format
version, 1), `c` (the chapter labels) and `r`, the records, each an array
[type, name, tag, chapter index or -1, url]; type 0 is a symbol, 1 a
glossary term, 2 a section, 3 an index term."
  (let ((chapters (make-hash-table :test 'equal))
        (labels '()))
    (flet ((chapter-index (label)
             (if (null label)
                 -1
                 (or (gethash label chapters)
                     (let ((index (hash-table-count chapters)))
                       (push label labels)
                       (setf (gethash label chapters) index))))))
      (let ((records (loop for (type name tag chapter url) in (search-records site)
                           collect (vector (getf *search-types* type) name tag
                                           (chapter-index chapter) url))))
        (json:make-json-object
         (list (cons "v" 1)
               (cons "c" (coerce (reverse labels) 'vector))
               (cons "r" (coerce records 'vector))))))))

(defun write-search-index (site directory)
  "Write SITE's search data to *SEARCH-INDEX-PATH* under DIRECTORY, as
compact JSON, and record it as a file of the site.  Return the pathname."
  (let ((file (merge-pathnames *search-index-path* directory)))
    (ensure-directories-exist file)
    (json:write-json-file (search-index site) file :compact t)
    (record-file (site-records site) *search-index-path*)
    file))
