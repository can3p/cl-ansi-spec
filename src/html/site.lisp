;;;; src/html/site.lisp
;;;;
;;;; The whole site (docs/site.md, "The whole site"): WRITE-SITE writes
;;;; every page of the page map in its order (defects.html last, so that
;;;; it lists what the other pages noted), copies the assets, records the
;;;; files of data/ the pages link and, unless told not to, writes data/:
;;;; the whole export, the sample export, the JSON Schema and the patch
;;;; files.  The link records are checked by the caller (LINK-PROBLEMS).

(in-package #:cl-ansi-spec/html)

(defparameter *site-data-files*
  (list (site-data-path "export" "manifest.json") (site-data-path "sample" "manifest.json")
        (site-data-path "schema" "model.schema.json"))
  "The files of data/ that pages link (about.html), besides the patches.")

(defun site-source-file (path)
  "The pathname of PATH under the system's src/html/ directory."
  (asdf:system-relative-pathname "cl-ansi-spec" (format nil "src/html/~A" path)))

(defun site-head-commit ()
  "The git commit of the system's checkout, or NIL outside one.  The
repository is named explicitly, so that no enclosing one is found; a
checkout whose .git is a file (a worktree) or without git gives NIL."
  (ignore-errors
   (let ((commit (string-trim '(#\Newline #\Space)
                              (uiop:run-program
                               (list "git" "--git-dir"
                                     (namestring (asdf:system-relative-pathname "cl-ansi-spec" ".git/"))
                                     "rev-parse" "HEAD")
                               :input nil :output :string :error-output nil))))
     (and (plusp (length commit)) commit))))

(defun site-copy (from directory path)
  "Copy the file FROM, byte for byte, to PATH under the site's DIRECTORY."
  (let ((to (merge-pathnames path directory)))
    (ensure-directories-exist to)
    (uiop:copy-file from to)))

(defun site-write-pages (site directory)
  "Write every page of SITE's page map under DIRECTORY, in the map's
order."
  (dolist (page (page-map-pages (site-page-map site)))
    (let ((file (page-file page directory)))
      (ensure-directories-exist file)
      (with-open-file (stream file :direction :output :if-exists :supersede
                                   :external-format :utf-8)
        (write-page page site stream)))))

(defun site-copy-fonts (directory)
  "Copy every file of the vendored fonts, their licences with them, to
assets/fonts/ under the site's DIRECTORY."
  (dolist (file (uiop:directory-files
                 (asdf:system-relative-pathname "cl-ansi-spec" *site-font-directory*)))
    (site-copy file directory (format nil "assets/fonts/~A" (file-namestring file)))))

(defun site-patch-names ()
  "The file names of the patches in force, in order."
  (mapcar #'patch:patch-name (patch:patch-set-patches (patch:current-patch-set))))

(defun site-file-row (directory path)
  "(PATH . SIZE) for the file PATH of the site under DIRECTORY."
  (cons path (with-open-file (stream (merge-pathnames path directory)
                                     :element-type '(unsigned-byte 8))
               (file-length stream))))

(defun site-write-data (site directory)
  "Write data/ of SITE under DIRECTORY: the whole export, the sample
export, the JSON Schema and a verbatim copy of every patch file.  Return
what was written, for data.html: a plist of :EXPORT, :SAMPLE and :PATCHES
(each a list of (SITE-PATH . SIZE)) and :SCHEMA (one such list)."
  (let ((data (merge-pathnames *site-data-directory* directory))
        (document (site-document site)))
    (flet ((rows (prefix records)
             (mapcar (lambda (path) (site-file-row directory (site-data-path prefix path)))
                     (cons "manifest.json" (mapcar #'car records)))))
      (let ((export (rows "export"
                          (exports:write-whole-export document (site-build-report site)
                                                      (merge-pathnames "export/" data)
                                                      :commit (or (site-commit site) "unknown"))))
            (sample (rows "sample"
                          (exports:write-sample-export document (merge-pathnames "sample/" data)
                                                       :commit (or (site-commit site) "unknown")))))
        (site-copy (exports:schema-pathname) directory (site-data-path "schema" "model.schema.json"))
        (dolist (name (site-patch-names))
          (site-copy (merge-pathnames name (patch:patch-directory)) directory
                     (sources-patch-path name)))
        (list :export export :sample sample
              :schema (list (site-file-row directory (site-data-path "schema" "model.schema.json")))
              :patches (mapcar (lambda (name) (site-file-row directory (sources-patch-path name)))
                               (site-patch-names)))))))

(defun write-site (document build-report directory &key (commit (site-head-commit)) (data t))
  "Write the site of DOCUMENT, the model's :DOCUMENT node built with the
BUILD-REPORT, under DIRECTORY: the assets, every page (defects.html
last) and, when DATA, data/.  The files of data/ the pages link are
recorded whether or not DATA is true.  COMMIT is the commit shown, NIL
when unknown.  Return the SITE, whose records the caller checks
(LINK-PROBLEMS) and whose site report it reads."
  (let* ((directory (uiop:ensure-directory-pathname directory))
         (site (make-site document :build-report build-report :commit commit))
         (records (site-records site)))
    (dolist (path *page-assets*)
      (site-copy (site-source-file path) directory path)
      (record-file records path))
    (site-copy-fonts directory)
    (dolist (path *site-data-files*)
      (record-file records path))
    (dolist (name (site-patch-names))
      (record-file records (sources-patch-path name)))
    (write-search-index site directory)
    ;; data/ first: data.html lists what was written.
    (when data
      (setf (site-data-files site) (site-write-data site directory))
      (loop for (nil rows) on (site-data-files site) by #'cddr
            do (dolist (row rows) (record-file records (car row)))))
    (site-write-pages site directory)
    site))
