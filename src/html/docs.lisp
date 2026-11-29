;;;; src/html/docs.lisp
;;;;
;;;; The documentation pages (docs/site.md, "Documentation pages"): the
;;;; page kind :GUIDE renders a Markdown file of the repository from the
;;;; registry *GUIDE-PAGES* in the documentation layout, and the page
;;;; kind :DATA (data.html) says what the site publishes under data/.

(in-package #:cl-ansi-spec/html)

;;; Links of the documents

(defparameter *docs-fallback-revision* "main"
  "The revision of the repository a link of a document names when the
site is built from no known commit.")

(defun docs-path-segments (directory href)
  "The segments of the path HREF, relative to DIRECTORY (a list of
segments), with . and .. resolved; :OUTSIDE when it leaves the repository
\(the repository's root itself is the empty list)."
  (let ((segments (copy-list directory)))
    (dolist (segment (uiop:split-string href :separator "/") segments)
      (cond ((or (string= segment "") (string= segment ".")))
            ((string= segment "..")
             (if segments
                 (setf segments (butlast segments))
                 (return-from docs-path-segments :outside)))
            (t (setf segments (append segments (list segment))))))))

(defun docs-resolve-href (href source page site)
  "The URL written for HREF, a link of the document SOURCE (a repository
path) on PAGE: an external or fragment-only link as it is, a link to
another registered document its site page, any other relative path the
repository's file at the build's commit (the repository itself for its
root).  A link that leaves the repository is a SITE-ERROR."
  (if (or (emit-external-p href) (uiop:string-prefix-p "#" href))
      href
      (let* ((hash (position #\# href))
             (path (subseq href 0 hash))
             (fragment (and hash (subseq href (1+ hash))))
             (segments (docs-path-segments
                        (butlast (remove "" (uiop:split-string source :separator "/")
                                         :test #'string=))
                        path))
             (target (and (listp segments) (format nil "~{~A~^/~}" segments)))
             (entry (find target *guide-pages* :key (lambda (guide) (getf (cdr guide) :source))
                                               :test #'string=)))
        (cond ((eq segments :outside)
               (site-fail "The link ~S of ~A leaves the repository." href source))
              ((null segments) (format nil "~A~@[#~A~]" *project-repository* fragment))
              (entry (relative-url (page-path page) (getf (cdr entry) :path) fragment))
              (t (format nil "~A/blob/~A/~A~@[#~A~]" *project-repository*
                         (or (site-commit site) *docs-fallback-revision*) target fragment))))))

;;; The pages

(defun guide-document (entry)
  "The MARKDOWN-DOCUMENT of the file of the registry ENTRY (its plist)."
  (let ((source (getf entry :source)))
    (read-markdown-file (asdf:system-relative-pathname "cl-ansi-spec" source) :file source)))

(defun guide-sidebar (page emitter)
  "Write the sidebar of the documentation PAGE: the documents, grouped,
the page's own marked as the current page."
  (dolist (group '(:guides :reference))
    (emit-element emitter :p '(:class "sidebar-heading") (navigation-label group))
    (with-element (emitter :ul :class "sidebar-list")
      (loop for (key . plist) in *guide-pages*
            when (eq (getf plist :group) group)
              do (with-element (emitter :li)
                   (emit-element emitter :a
                                 (list :href (href-to (page-at (page-map page) (getf plist :path)) page)
                                       :aria-current (and (eq key (page-label page)) "page"))
                                 (getf plist :title)))))))

(defun guide-rail (document entry emitter)
  "Write the rail of a documentation page: its headings of level 2 and
3 (down to the entry's :RAIL-DEPTH), nothing when it has none."
  (let* ((depth (getf entry :rail-depth 3))
         (headings (remove-if-not (lambda (heading) (<= 2 (first heading) depth))
                                  (markdown-document-headings document))))
    (when headings
      (emit-element emitter :p '(:class "rail-heading") (navigation-label :on-this-page))
      (with-element (emitter :ul :class "rail-list")
        (loop for (level id text) in headings
              do (with-element (emitter :li :class (and (= level 3) "rail-sub"))
                   (emit-element emitter :a (list :href (format nil "#~A" id)) text)))))))

(define-page-kind :guide (page emitter)
  (let* ((entry (guide-entry (page-label page)))
         (document (guide-document entry))
         (site (emitter-site emitter))
         (*markdown-link-resolver*
           (lambda (href) (docs-resolve-href href (getf entry :source) page site))))
    (with-doc-layout (emitter :sidebar (guide-sidebar page emitter)
                              :rail (guide-rail document entry emitter))
      (with-element (emitter :article :class "doc")
        (markdown-emit emitter document)))))

;;; data.html

(defparameter *data-texts*
  '(:lede "Everything the site shows is built from a model of the standard. The model is published here as files, unchanged, beside the pages: read it from any language, or rebuild the site from it."
    :export "The whole export"
    :export-text "Every chapter of the standard, the glossary and the index, each as JSON and as S-expressions with the same content, with the build's report and a manifest that lists every file with its SHA-256."
    :sample "The sample export"
    :sample-text "A few dictionary entries in the same two formats: enough to build a reader against, in a fraction of the size."
    :schema "The JSON Schema"
    :schema-text "The schema every JSON file of the exports validates against; the model reference describes the same node kinds."
    :patches "The patches"
    :patches-text "The corrections applied to the draft's TeX sources before the model is built, as unified diffs, each independent of the others."
    :file "File" :what "What it is" :size "Size"
    :manifest "Lists every file of the export with its SHA-256, the schema's version and the patches applied."
    :report "What the build could not resolve: the unresolved references and the TeX errors it recovered from, each with its place in the sources."
    :glossary "The glossary's groups."
    :index "The index entries of the sources."
    :chapter "~A, as ~A."
    :entry "The dictionary entry ~A, as ~A."
    :patch "~A, a patch to the sources."
    :json "JSON" :sexp "S-expressions"
    :not-written "The files are not part of this build; this page lists them when the site is built with its data."
    :guide-pointer "How to read the files: ")
  "The words of data.html, by key.")

(defun data-text (key)
  "The text KEY of *DATA-TEXTS*."
  (or (getf *data-texts* key) (site-fail "No data text ~S." key)))

(defun data-size-text (bytes)
  "BYTES as a short size."
  (cond ((< bytes 1024) (format nil "~D B" bytes))
        ((< bytes (* 1024 1024)) (format nil "~,1F KB" (/ bytes 1024)))
        (t (format nil "~,1F MB" (/ bytes 1024 1024)))))

(defun data-chapter-label (id site)
  "The words for the chapter file named ID: its number and title."
  (let ((document (site-document site)))
    (loop for chapter in (append (node-field-value document :front-matter)
                                 (node-field-value document :chapters))
          when (equal (node-field-value chapter :id) id)
            do (return (format nil "~@[Chapter ~A, ~]~A" (node-field-value chapter :number)
                               (plain-text (node-field-value chapter :title)))))))

(defun data-file-description (path site)
  "The line for the file PATH (relative to its export's directory)."
  ;; Plain string operations: a site path is no namestring, and a name with
  ;; a * or ? in it would be wild to the pathname functions.
  (let* ((slash (position #\/ path :from-end t))
         (name (subseq path (if slash (1+ slash) 0)))
         (dot (position #\. name :from-end t))
         (type (and dot (subseq name (1+ dot))))
         (format-name (data-text (if (equal type "json") :json :sexp)))
         (base (subseq name 0 dot))
         (directory (and slash (subseq path (1+ (or (position #\/ path :end slash :from-end t) -1))
                                       slash))))
    (cond ((string= name "manifest.json") (data-text :manifest))
          ((string= name "report.json") (data-text :report))
          ((string= base "glossary") (format nil "~A ~A" (data-text :glossary) format-name))
          ((string= base "index") (format nil "~A ~A" (data-text :index) format-name))
          ((equal directory "chapters")
           (format nil (data-text :chapter) (or (data-chapter-label base site) base) format-name))
          ((equal directory "entries") (format nil (data-text :entry) base format-name))
          (t ""))))

(defun data-section (emitter key text-key rows describe)
  "Write the section KEY of data.html: its heading, the text TEXT-KEY, then the
table of ROWS, each (SITE-PATH . SIZE), described by the function
DESCRIBE of a row's site path."
  (with-element (emitter :section :class "data-section")
    (emit-element emitter :h2 '() (data-text key))
    (emit-element emitter :p '() (data-text text-key))
    (when rows
      (with-element (emitter :table :class "data-files")
        (with-element (emitter :thead)
          (with-element (emitter :tr)
            (dolist (head '(:file :what :size))
              (emit-element emitter :th '() (data-text head)))))
        (with-element (emitter :tbody)
          (loop for (path . size) in rows
                do (with-element (emitter :tr)
                     (with-element (emitter :td)
                       (emit-element emitter :a (list :href (page-url emitter path))
                                     (subseq path (length *site-data-directory*))))
                     (emit-element emitter :td '() (funcall describe path))
                     (emit-element emitter :td '(:class "size") (data-size-text size)))))))
    (unless rows
      (emit-element emitter :p '(:class "data-note") (data-text :not-written)))))

(defun data-subpath (path directory)
  "PATH, a site path under data/DIRECTORY/, relative to it."
  (subseq path (length (site-data-path directory ""))))

(define-page-kind :data (page emitter)
  (let* ((site (emitter-site emitter))
         (files (site-data-files site))
         (guide (page-at (page-map page) (getf (guide-entry :json) :path))))
    (with-element (emitter :article :class "data")
      (emit-element emitter :h1 '() (page-title page))
      (with-element (emitter :p)
        (emit-text emitter (data-text :lede))
        (emit-text emitter " ")
        (emit-text emitter (data-text :guide-pointer))
        (emit-element emitter :a (list :href (href-to guide page)) (page-title guide))
        (emit-text emitter "."))
      (data-section emitter :export :export-text (getf files :export)
                    (lambda (path) (data-file-description (data-subpath path "export") site)))
      (data-section emitter :sample :sample-text (getf files :sample)
                    (lambda (path) (data-file-description (data-subpath path "sample") site)))
      (data-section emitter :schema :schema-text (getf files :schema)
                    (lambda (path) (declare (ignore path)) (data-text :schema-text)))
      (data-section emitter :patches :patches-text (getf files :patches)
                    (lambda (path)
                      (format nil (data-text :patch) (sources-patch-title (file-namestring path))))))))
