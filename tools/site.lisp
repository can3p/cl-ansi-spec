;;;; tools/site.lisp
;;;;
;;;; Write the whole site to build/site/ (docs/site.md, "The whole
;;;; site"): the model built once, every page, the assets and data/.
;;;; Prints the number of pages, the problems of the build and of the
;;;; site report by kind, then every violation of the link invariants,
;;;; which alone fail the run.
;;;;
;;;; Usage: make site [OUT=build/site/]

(load (merge-pathnames "setup.lisp" *load-truename*))

(in-package #:cl-ansi-spec.tools)

(configure-asdf)
(let ((*standard-output* (make-broadcast-stream)))
  (asdf:load-system "cl-ansi-spec"))

(defun print-counts (heading counts)
  "Print HEADING, then COUNTS, an alist (kind . count), one line each."
  (format t "~A~%" heading)
  (loop for (kind . count) in counts
        do (format t "-- ~(~A~) x~D~%" kind count)))

(with-exit-status
  (let ((out (let ((given (uiop:getenv "OUT")))
               (if (and given (string/= given ""))
                   (uiop:ensure-directory-pathname given)
                   (merge-pathnames "build/site/" *root*))))
        (build-counts '()))
    ;; Only a previous site is replaced: never an arbitrary directory.
    (when (and (probe-file out)
               (not (and (uiop:directory-exists-p out)
                         (probe-file (merge-pathnames "defects.html" out))
                         (probe-file (merge-pathnames "assets/site.css" out)))))
      (error "~A exists and is not a site (no defects.html, assets/site.css): left alone." out))
    (uiop:delete-directory-tree out :validate t :if-does-not-exist :ignore)
    (multiple-value-bind (document report) (cl-ansi-spec/model:build-document)
      (let* ((site (cl-ansi-spec/html:write-site document report out))
             (pages (cl-ansi-spec/html:page-map-pages (cl-ansi-spec/html:site-page-map site)))
             (problems (cl-ansi-spec/html:link-problems (cl-ansi-spec/html:site-records site))))
        (dolist (problem (cl-ansi-spec/model:build-report-problems report))
          (let ((entry (assoc (cl-ansi-spec/model:problem-kind problem) build-counts)))
            (if entry
                (incf (cdr entry))
                (push (cons (cl-ansi-spec/model:problem-kind problem) 1) build-counts))))
        (setf build-counts (nreverse build-counts))
        (format t "Wrote ~D pages, the assets and data/ to ~A~%" (length pages) out)
        (print-counts "Build report:" build-counts)
        (print-counts "Site report:" (cl-ansi-spec/html:site-report-counts
                                      (cl-ansi-spec/html:site-site-report site)))
        (dolist (problem problems)
          (format t "!! ~A: ~A: ~A~%" (cl-ansi-spec/html:link-problem-from problem)
                  (cl-ansi-spec/html:link-problem-href problem)
                  (cl-ansi-spec/html:link-problem-reason problem)))
        (format t "~D link problem~:P~%" (length problems))
        (null problems)))))
