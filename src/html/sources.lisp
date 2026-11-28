;;;; src/html/sources.lisp
;;;;
;;;; The page kind of sources.html (docs/site.md, "Sources and defects"):
;;;; where the text comes from: the upstream repository and commit and
;;;; the sources' notice (*PROVENANCE*), this repository's spec/tex/ at
;;;; the build's commit, then every applied patch in order, each with its
;;;; reason, its files, its digest, a link to its copy under data/patches/
;;;; and its diff.

(in-package #:cl-ansi-spec/html)

(defparameter *sources-labels*
  '((:upstream . "Upstream")
    (:repository . "Repository")
    (:directory . "Directory")
    (:commit . "Commit")
    (:date . "Date")
    (:archive . "Archive")
    (:notice . "Notice")
    (:licence . "Licence of the repository's own code")
    (:this-repository . "This repository")
    (:patches . "Patches")
    (:files . "Files changed")
    (:archive-path . "Archive path")
    (:digest . "SHA-256")
    (:copy . "Copy of the patch")
    (:diff . "Diff"))
  "The words of sources.html that the model and *PROVENANCE* do not give.")

(defun sources-label (key)
  "The label of KEY in *SOURCES-LABELS*."
  (or (cdr (assoc key *sources-labels*))
      (error "No sources label for ~S." key)))

(defparameter *sources-introduction*
  (list "The text of the standard is the draft dpANS3 in TeX, taken
unmodified from the repository below; this site reads that text through
the patches listed further down, each of which repairs one defect of the
sources and is applied in order.")
  "The paragraphs that open sources.html.")

(defun sources-patch-path (name)
  "The site path of the copy of the patch file NAME."
  (format nil "data/patches/~A" name))

(defun sources-patch-number (name)
  "The number of the patch file NAME: its first four characters (names
of a loaded patch set are checked by LOAD-PATCH-SET)."
  (subseq name 0 4))

(defun sources-patch-title (name)
  "The words of the patch file NAME, after its number, without its type."
  (substitute #\Space #\- (subseq name 5 (- (length name) (length ".patch")))))

(defun sources-patch-text (name)
  "The text of the patch file NAME, as in patches/."
  (uiop:read-file-string (merge-pathnames name (patch:patch-directory))
                         :external-format :utf-8))

(defun sources-patch-digest (set name)
  "The SHA-256 of the patch file NAME, as the patch set SET recorded it."
  (second (assoc name (patch:applied-patches set) :test #'string=)))

(defun sources-write-fact (emitter label value)
  "Write one term and description of a description list."
  (emit-element emitter :dt '() label)
  (with-element (emitter :dd)
    (funcall value)))

(defun sources-write-provenance (emitter site)
  "Write the upstream facts and the place of this repository's spec/tex/."
  (flet ((fact (key label &optional link)
           (let ((value (getf *provenance* key)))
             (sources-write-fact
              emitter label
              (lambda ()
                (cond (link (emit-element emitter :a (list :href value) value))
                      ((member key '(:commit :directory :archive-path))
                       (emit-element emitter :code '() value))
                      (t (emit-text emitter value))))))))
    (with-element (emitter :section :id "upstream")
      (emit-element emitter :h2 '() (sources-label :upstream))
      (with-element (emitter :dl)
        (fact :repository (sources-label :repository) t)
        (fact :directory (sources-label :directory))
        (fact :commit (sources-label :commit))
        (fact :date (sources-label :date))
        (fact :archive (sources-label :archive))
        (fact :archive-path (sources-label :archive-path))
        (fact :notice (sources-label :notice))
        (fact :repository-licence (sources-label :licence))))
    (with-element (emitter :section :id "this-repository")
      (emit-element emitter :h2 '() (sources-label :this-repository))
      (with-element (emitter :p)
        (let ((commit (site-commit site)))
          (if commit
              (emit-element emitter :a
                            (list :href (format nil "~A/tree/~A/spec/tex" *project-repository* commit))
                            "spec/tex/")
              (emit-element emitter :code '() "spec/tex/"))
          (emit-text emitter " at commit ")
          (emit-element emitter :code '() (or commit (navigation-label :unknown))))))))

(defun sources-write-patch (emitter page set patch)
  "Write the section of PATCH, a patch of the patch set SET."
  (let ((name (patch:patch-name patch)))
    (with-element (emitter :article :class "patch" :id (format nil "patch-~A" (sources-patch-number name)))
      (emit-element emitter :h3 '() (format nil "~A ~A" (sources-patch-number name)
                                            (sources-patch-title name)))
      (emit-element emitter :pre '(:class "patch-reason")
                    (string-trim '(#\Newline #\Space) (patch:patch-header patch)))
      (with-element (emitter :dl)
        (emit-element emitter :dt '() (sources-label :files))
        (with-element (emitter :dd)
          (with-element (emitter :ul)
            (dolist (file (patch:patch-files patch))
              (emit-element emitter :li '() (patch:file-patch-path file)))))
        (emit-element emitter :dt '() (sources-label :digest))
        (with-element (emitter :dd)
          (emit-element emitter :code '() (sources-patch-digest set name)))
        (emit-element emitter :dt '() (sources-label :copy))
        (with-element (emitter :dd)
          (emit-element emitter :a (list :href (relative-url (page-path page) (sources-patch-path name)))
                        name)))
      (with-element (emitter :details)
        (emit-element emitter :summary '() (sources-label :diff))
        (emit-element emitter :pre '(:class "diff") (sources-patch-text name))))))

(define-page-kind :sources (page emitter)
  (let ((set (patch:current-patch-set)))
    (with-element (emitter :article :class "sources")
      (emit-element emitter :h1 '() (page-title page))
      (dolist (paragraph *sources-introduction*)
        (emit-element emitter :p '() paragraph))
      (sources-write-provenance emitter (emitter-site emitter))
      (with-element (emitter :section :id "patches")
        (emit-element emitter :h2 '() (sources-label :patches))
        (if (patch:patch-set-patches set)
            (dolist (patch (patch:patch-set-patches set))
              (sources-write-patch emitter page set patch))
            (emit-element emitter :p '() (navigation-label :none)))))))
