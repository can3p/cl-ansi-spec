;;;; src/html/pages.lisp
;;;;
;;;; Where everything goes (docs/site.md, "Site paths" and "Pages"): the
;;;; encoding of ids as file names and fragments (SITE-NAME), the page
;;;; map built once from the model before any page is written (which
;;;; node has a page of its own, which a fragment, the page every node is
;;;; rendered on), the page kinds that write the pages, and HREF-TO, the
;;;; relative link from a page to any target.

(in-package #:cl-ansi-spec/html)

;;; Site names: an injective, reversible encoding of ids

(defun pages-utf-8-octets (string)
  "The UTF-8 encoding of STRING, a list of octets."
  (loop for char across string
        for code = (char-code char)
        append (cond ((< code #x80) (list code))
                     ((< code #x800) (list (logior #xC0 (ash code -6))
                                           (logior #x80 (logand code #x3F))))
                     ((< code #x10000) (list (logior #xE0 (ash code -12))
                                             (logior #x80 (logand (ash code -6) #x3F))
                                             (logior #x80 (logand code #x3F))))
                     (t (list (logior #xF0 (ash code -18))
                              (logior #x80 (logand (ash code -12) #x3F))
                              (logior #x80 (logand (ash code -6) #x3F))
                              (logior #x80 (logand code #x3F)))))))

(defun pages-utf-8-string (octets)
  "The string whose UTF-8 encoding is OCTETS, a list."
  (with-output-to-string (out)
    (loop while octets
          do (let* ((first (pop octets))
                    (extra (cond ((< first #x80) 0) ((< first #xE0) 1)
                                 ((< first #xF0) 2) (t 3)))
                    (code (if (zerop extra)
                              first
                              (logand first (ash #x3F (- extra))))))
               (dotimes (i extra)
                 (setf code (logior (ash code 6) (logand (pop octets) #x3F))))
               (write-char (code-char code) out)))))

(defun pages-name-char-p (code)
  "True for the octets a site name keeps as they are: a-z, 0-9 and -."
  (or (<= (char-code #\a) code (char-code #\z))
      (<= (char-code #\0) code (char-code #\9))
      (= code (char-code #\-))))

(defun site-name (id)
  "The site name of ID, a string: its UTF-8 octets, a-z, 0-9 and -
kept, every other one written _XX (two upper-case hex digits), so that
names differing only by case stay apart on a case-insensitive file
system.  Injective, and SITE-NAME-ID reverses it."
  (with-output-to-string (out)
    (dolist (octet (pages-utf-8-octets id))
      (if (pages-name-char-p octet)
          (write-char (code-char octet) out)
          (format out "_~2,'0X" octet)))))

(defun site-name-id (name)
  "The id whose site name is NAME; an error when NAME is no site name."
  (let ((id (handler-case
                (let ((octets '()) (i 0))
                  (loop while (< i (length name))
                        do (if (char= (char name i) #\_)
                               (progn (push (parse-integer name :start (1+ i) :end (+ i 3)
                                                                :radix 16)
                                            octets)
                                      (incf i 3))
                               (progn (push (char-code (char name i)) octets)
                                      (incf i))))
                  (pages-utf-8-string (nreverse octets)))
              (error () nil))))
    (unless (and id (string= (site-name id) name))
      (site-fail "~S is not a site name." name))
    id))

;;; Pages and the page map

(defstruct (page (:constructor make-page (path kind &key node label items)))
  "A page of the site: its PATH relative to the site's root, its KIND
(the page kind that writes it: a node kind for a node's page, else
:GLOSSARY-INDEX, :INDEX-INDEX, :INDEX-GROUP, :ABOUT, :SOURCES or
:DEFECTS), its NODE (or NIL), its LABEL (an index group's heading), its
ITEMS (an index group's entries, the groups of the two index pages, in
order) and the page MAP it belongs to."
  (path "" :type string :read-only t)
  (kind nil :type keyword :read-only t)
  (node nil :read-only t)
  (label nil :read-only t)
  (items '() :type list)
  (map nil))

(defstruct (page-map (:constructor %make-page-map (document)))
  "Where every node of DOCUMENT is rendered: PAGES, in the order they are
written (DEFECTS last); BY-PATH, each page by its path; PLACES, each
node with a page or a fragment of its own to a PAGES-PLACE; ON-PAGE,
every node to the page it is rendered on; TARGETS, each addressable node
by (target-kind . id); FRAGMENTS, by page, the fragments given so far."
  (document nil :read-only t)
  (pages '() :type list)
  (by-path (make-hash-table :test 'equal) :read-only t)
  (places (make-hash-table :test 'eq) :read-only t)
  (on-page (make-hash-table :test 'eq) :read-only t)
  (targets (make-hash-table :test 'equal) :read-only t)
  (fragments (make-hash-table :test 'equal) :read-only t))

(defstruct (pages-place (:constructor pages-make-place (page fragment duplicate)))
  "Where a node is placed: its PAGE, its FRAGMENT there (NIL for the
node of the page), and DUPLICATE, true when the fragment's plain form
was already given on the page (a :DUPLICATE-FRAGMENT)."
  (page nil :read-only t)
  (fragment nil :read-only t)
  (duplicate nil :read-only t))

(defparameter *pages-fragment-prefixes*
  '((:section . "sec") (:figure . "fig") (:glossary-entry . "g") (:index-entry . "idx"))
  "The node kinds placed under a fragment of the page they stand on,
with the prefix of their fragment, <prefix>-<site name>.")

(defparameter *pages-repeatable-fragments* '(:index-entry)
  "The fragment kinds a page may hold twice without a defect: the
sources index one name at several places of one page.  A repeat gets a
numbered suffix all the same.")

(defparameter *index-other-group* "other"
  "The site name of the index page of the entries that do not begin with
a letter.")

(defparameter *guide-pages*
  '((:overview :path "guide/overview.html" :source "docs/guide/overview.md"
               :title "What this site is" :group :guides)
    (:lisp :path "guide/lisp.html" :source "docs/guide/lisp.md"
           :title "Use it from Common Lisp" :group :guides)
    (:json :path "guide/json.html" :source "docs/guide/json.md"
           :title "The JSON export" :group :guides)
    (:consuming :path "guide/consuming.html" :source "docs/consuming.md"
                :title "Consuming the exports" :group :reference)
    (:model-reference :path "guide/model-reference.html" :source "docs/model-reference.md"
                      :title "Model reference" :group :reference :rail-depth 2))
  "The documentation pages, in order: each is (KEY . PLIST) with the page's
:PATH, the repository file it renders (:SOURCE), its :TITLE (the file's
first heading), its sidebar :GROUP (:GUIDES or :REFERENCE) and, when its
rail lists no h3, a :RAIL-DEPTH.  The page's label is its key.")

(defun guide-entry (key)
  "The plist of the documentation page KEY of *GUIDE-PAGES*."
  (or (cdr (assoc key *guide-pages*)) (site-fail "No documentation page ~S." key)))

(defparameter *site-data-directory* "data/"
  "The directory of the site, relative to its root, that holds the
published data: the exports, the schema and the patches.")

(defun site-data-path (&rest parts)
  "The site path of the file under *SITE-DATA-DIRECTORY* named by PARTS,
joined with slashes."
  (format nil "~A~{~A~^/~}" *site-data-directory* parts))

(defparameter *data-page-path* "data.html"
  "The path of the page that lists the downloadable data.")

(defun pages-add-page (map page)
  "Add PAGE to MAP.  Two pages at one path is a fault of the page map."
  (when (gethash (page-path page) (page-map-by-path map))
    (site-fail "Two pages at ~A." (page-path page)))
  (setf (page-map page) map
        (gethash (page-path page) (page-map-by-path map)) page)
  (push page (page-map-pages map))
  page)

(defun pages-fragment (map page base kind)
  "A fragment for a node of KIND on PAGE, BASE its plain form: BASE the
first time, BASE~2, BASE~3, … after (no site name holds a ~, so a repeat
never meets another node's fragment); and whether it is a repeat that
is a defect."
  (let* ((table (or (gethash (page-path page) (page-map-fragments map))
                    (setf (gethash (page-path page) (page-map-fragments map))
                          (make-hash-table :test 'equal))))
         (count (incf (gethash base table 0))))
    (if (= count 1)
        (values base nil)
        (values (pages-repeat-name base count)
                (not (member kind *pages-repeatable-fragments*))))))

(defun pages-repeat-name (name count)
  "NAME's COUNTth repeat: NAME~COUNT."
  (format nil "~A~~~D" name count))

(defun pages-free-path (map path)
  "PATH, or, when a page of MAP is there already (two nodes of one kind
sharing an id), the first of PATH's repeats (car~2.html) that is free;
and whether it is a repeat."
  (if (not (gethash path (page-map-by-path map)))
      (values path nil)
      (let ((stem (subseq path 0 (- (length path) (length ".html")))))
        (loop for count from 2
              for candidate = (format nil "~A.html" (pages-repeat-name stem count))
              unless (gethash candidate (page-map-by-path map))
                return (values candidate t)))))

(defun pages-own-page (node)
  "The path of the page NODE has of its own, or NIL."
  (flet ((id () (site-name (node-field-value node :id))))
    (case (node-kind node)
      (:document "index.html")
      (:chapter (format nil "chapters/~A.html" (id)))
      (:section (and (eql 1 (node-field-value node :level))
                     (format nil "sections/~A.html" (id))))
      (:dictionary-entry (format nil "entries/~A.html" (id)))
      (:glossary-group (format nil "glossary/~A.html"
                               (site-name (string-downcase (node-field-value node :letter))))))))

(defun pages-fragment-base (node)
  "The plain fragment of NODE on the page it stands on, or NIL when it
has none."
  (let ((prefix (cdr (assoc (node-kind node) *pages-fragment-prefixes*))))
    (and prefix
         (format nil "~A-~A" prefix
                 (site-name (node-field-value node (if (eq (node-kind node) :index-entry)
                                                       :text
                                                       :id)))))))

(defun pages-target-kinds ()
  "An alist from each node kind a target kind points to, to that target
kind."
  (mapcar (lambda (declaration)
            (cons (target-kind-node declaration) (definition-name declaration)))
          (target-kinds)))

(defun pages-index-group (text)
  "The site name of the index page of an index entry whose text is TEXT:
its first letter in lower case, or *INDEX-OTHER-GROUP*."
  (let ((first (and (plusp (length text)) (char text 0))))
    (if (and first (char<= #\a (char-downcase first) #\z))
        (string (char-downcase first))
        *index-other-group*)))

(defun pages-place-nodes (map document)
  "Walk DOCUMENT, giving each node its page (a page of its own, or the
page of the nearest ancestor with one) and its fragment, in document
order; return the index entries met, in order."
  (let ((target-kinds (pages-target-kinds)) (index-entries '()))
    (labels ((walk (value page)
               (typecase value
                 (node (visit value page))
                 (cons (dolist (item value) (walk item page)))))
             (visit (node page)
               (let ((own (pages-own-page node)) (base (pages-fragment-base node)))
                 (cond (own
                        (multiple-value-bind (path duplicate) (pages-free-path map own)
                          (setf page (pages-add-page map (make-page path (node-kind node) :node node)))
                          (setf (gethash node (page-map-places map))
                                (pages-make-place page nil duplicate))))
                       (base
                        (multiple-value-bind (fragment duplicate)
                            (pages-fragment map page base (node-kind node))
                          (setf (gethash node (page-map-places map))
                                (pages-make-place page fragment duplicate)))))
                 (setf (gethash node (page-map-on-page map)) page)
                 (let ((target-kind (cdr (assoc (node-kind node) target-kinds))))
                   (when target-kind
                     (let ((key (cons target-kind (node-field-value node :id))))
                       ;; The first of two nodes sharing an id is the
                       ;; target: the model reports the others.
                       (unless (gethash key (page-map-targets map))
                         (setf (gethash key (page-map-targets map)) node)))))
                 (when (eq (node-kind node) :index-entry)
                   (push node index-entries))
                 (dolist (field (node-fields (node-kind node)))
                   (walk (node-field-value node field) page)))))
      (walk document nil))
    (nreverse index-entries)))

(defun pages-add-index (map index-entries)
  "Add the index pages of MAP: one per group of INDEX-ENTRIES (by the
first character of their text: the letters in order, then the rest),
and the page listing them."
  (let ((groups '()))
    (dolist (entry index-entries)
      (let* ((group (pages-index-group (node-field-value entry :text)))
             (cell (assoc group groups :test #'string=)))
        (if cell
            (push entry (cdr cell))
            (push (list group entry) groups))))
    (let* ((sorted (sort groups (lambda (a b)
                                  (cond ((string= a *index-other-group*) nil)
                                        ((string= b *index-other-group*) t)
                                        (t (string< a b))))
                         :key #'car))
           (pages (loop for (group . entries) in sorted
                        collect (make-page (format nil "index/~A.html" group) :index-group
                                           :label (if (string= group *index-other-group*)
                                                      nil
                                                      (string-upcase group))
                                           :items (reverse entries)))))
      (pages-add-page map (make-page "index/index.html" :index-index :items pages))
      (dolist (page pages)
        (pages-add-page map page)))))

(defun build-page-map (document)
  "The page map of DOCUMENT, a :DOCUMENT node: the pages of the document,
its chapters, the sections of level 1 and the dictionary entries, the
glossary groups, in document order; then the glossary's page, the
index's pages, about.html, sources.html and defects.html, which is
written last."
  (let* ((map (%make-page-map document))
         (index-entries (pages-place-nodes map document)))
    (let ((groups (remove-if-not (lambda (page) (eq (page-kind page) :glossary-group))
                                 (reverse (page-map-pages map)))))
      (pages-add-page map (make-page "glossary/index.html" :glossary-index :items groups)))
    (pages-add-index map index-entries)
    (loop for (key . plist) in *guide-pages*
          do (pages-add-page map (make-page (getf plist :path) :guide :label key)))
    (pages-add-page map (make-page *data-page-path* :data))
    (pages-add-page map (make-page "about.html" :about))
    (pages-add-page map (make-page "sources.html" :sources))
    (pages-add-page map (make-page "defects.html" :defects))
    (setf (page-map-pages map) (nreverse (page-map-pages map)))
    map))

(defun find-page (map kind)
  "The first page of KIND in MAP (:ABOUT, :DOCUMENT, …), or NIL."
  (find kind (page-map-pages map) :key #'page-kind))

(defun page-at (map path)
  "The page of MAP at PATH, or NIL."
  (values (gethash path (page-map-by-path map))))

(defun page-of (node map)
  "The page of MAP NODE is rendered on: its own, or that of the nearest
ancestor with one; NIL for a node not in MAP's document."
  (values (gethash node (page-map-on-page map))))

(defun node-fragment (node map)
  "The fragment of NODE on its page (sec-…, fig-…, g-…, idx-…), or NIL
when it has none (a node of its own page, or a node not placed)."
  (let ((place (gethash node (page-map-places map))))
    (and place (pages-place-fragment place))))

(defun fragment-duplicate-p (node map)
  "True when NODE's fragment repeats one its page already gives a node of
its kind, or NODE's page repeats another node's path (two nodes of one
kind sharing an id): a :DUPLICATE-FRAGMENT to note when it is written."
  (let ((place (gethash node (page-map-places map))))
    (and place (pages-place-duplicate place))))

(defun target-node (target map)
  "The node of MAP a TARGET (a resolved reference) points to, or NIL."
  (values (gethash (cons (target-kind target) (target-id target)) (page-map-targets map))))

;;; Page kinds

(defvar *page-kinds* (make-hash-table :test 'eq)
  "The page kinds: each page kind (a keyword) to the function of a PAGE
and an EMITTER that writes the page's content inside the page shell.")

(defmacro define-page-kind (kind (page emitter) &body body)
  "Define the writer of the pages of KIND (a node kind, or :ABOUT,
:INDEX-GROUP, …): BODY writes, with EMITTER, the content of PAGE, inside
the page shell (WRITE-PAGE).  Each kind has one writer; defining it
again replaces it."
  `(progn
     (setf (gethash ,kind *page-kinds*)
           (lambda (,page ,emitter)
             (declare (ignorable ,page))
             ,@body))
     ,kind))

(defun find-page-kind (kind)
  "The writer of the pages of KIND, or NIL."
  (values (gethash kind *page-kinds*)))

(defun page-kinds ()
  "The page kinds defined, sorted."
  (sort (loop for kind being the hash-keys of *page-kinds* collect kind) #'string<))

;;; Links

(defun href-to (target from-page)
  "The relative URL, from FROM-PAGE, of TARGET: a resolved reference (a
TARGET of any target kind), a PAGE, or a node of FROM-PAGE's map; with
the fragment of the node when it has one.  NIL when TARGET is NIL or
not placed: the caller renders it unresolved."
  (let ((map (page-map from-page)))
    (flet ((url (page fragment) (relative-url (page-path from-page) (page-path page) fragment)))
      (etypecase target
        (null nil)
        (page (url target nil))
        (target (let ((node (target-node target map)))
                  (and node (href-to node from-page))))
        (node (let ((place (gethash target (page-map-places map))))
                (cond (place (url (pages-place-page place) (pages-place-fragment place)))
                      ((page-of target map) (url (page-of target map) nil)))))))))
