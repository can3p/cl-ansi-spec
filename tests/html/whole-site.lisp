;;;; tests/html/whole-site.lisp
;;;;
;;;; The whole site (docs/site.md, "The whole site"): every page of the
;;;; whole model written into a temporary directory, without data/, after
;;;; the job runs the fixtures keep are forgotten (for the heap), the
;;;; model dropped at the end.  Every href resolves (the one failure of a
;;;; site build); the site report's counts are pinned; its unresolved
;;;; references are the build report's, span for span; every problem of
;;;; both reports is listed on defects.html.

(in-package #:cl-ansi-spec/tests)

(define-test whole-site
  :parent html
  :description "Every page of the whole model.")

(defparameter *whole-site-counts* '((:unresolved-reference . 564))
  "The site report's counts by kind for the whole model (a ratchet: a
change that lowers one re-pins it, one that raises it fails).")

(defparameter *whole-site-search-index-limit* 2000000
  "The most bytes search.json may hold: it lists every symbol, section and
term once and was about 0.2 MB when the limit was set, so the limit,
ten times that, catches a runaway list of records, not growth of the
standard.")

(defparameter *whole-site-seconds* 60
  "The budget for writing every page, beyond the model's build.")

(defparameter *whole-site-target-less-kinds*
  '(:unresolved-term :unresolved-reference :ambiguous-reference)
  "The kinds of the build report's problems at a reference left without
a target, which the site renders unresolved.  The export report's other
reference kinds (:ambiguous-term, :missing-sense) keep their target.")

(defun whole-site-span-key (span)
  "SPAN as (file start), or NIL."
  (and span (list (model:span-file span) (model:span-start span))))

(defun whole-site-item-text (message span)
  "The start of the item defects.html writes for a problem of MESSAGE at
SPAN, as the emitter escapes it."
  (with-output-to-string (stream)
    (let ((emitter (html:make-emitter stream "defects.html")))
      (html:with-element (emitter :li)
        (html:emit-text emitter message)
        (when span
          (html:emit-text emitter " ")
          (html:emit-element emitter :code '(:class "defect-span")
                             (format nil "~A:~D" (model:span-file span) (model:span-line span))))))))

(defun whole-site-item-prefix (message span)
  "WHOLE-SITE-ITEM-TEXT without its end tag."
  (let ((text (whole-site-item-text message span)))
    (subseq text 0 (search "</li>" text :from-end t))))

(defun whole-site-unlisted (site text)
  "The problems of SITE's two reports whose items are not on its
defects.html, whose TEXT is given, in the order of the page's groups; a
build problem rendered unresolved must also link its place."
  (let ((start 0) (unlisted '()))
    (dolist (group (html:defects-groups site) (nreverse unlisted))
      (dolist (problem (html:defects-group-items group))
        (multiple-value-bind (message span)
            (if (typep problem 'html:site-problem)
                (values (html:site-problem-message problem) (html:site-problem-span problem))
                (values (model:problem-message problem) (model:problem-span problem)))
          (let* ((prefix (whole-site-item-prefix message span))
                 (at (search prefix text :start2 start)))
            (if (null at)
                (push problem unlisted)
                (let ((end (+ at (length prefix))))
                  (when (and (not (typep problem 'html:site-problem))
                             (member (model:problem-kind problem) *whole-site-target-less-kinds*)
                             (not (eql end (search " · <a class=\"defect-place\"" text
                                                   :start2 end :end2 (min (length text) (+ end 40))))))
                    (push problem unlisted))
                  (setf start end)))))))))

(defun whole-site-check-search (site directory)
  "search.json of the whole site: mapcar, a glossary term and a section
are found, no record repeats, every URL resolves, the file is compact."
  (let* ((file (merge-pathnames html:*search-index-path* directory))
         (records (html:search-records site)))
    (true (probe-file file))
    (true (< (with-open-file (stream file) (file-length stream)) *whole-site-search-index-limit*))
    (is equal '(:symbol "mapcar" "Function" "14 Conses" "entries/mapc.html")
        (find "mapcar" records :key #'second :test #'string=))
    (true (find :glossary records :key #'first))
    (true (find-if (lambda (r) (and (eq (first r) :section) (string= (second r) "Evaluation")))
                   records))
    (is = (length records)
        (length (remove-duplicates records :test #'equal
                                          :key (lambda (r) (list (first r) (string-downcase (second r)))))))
    (is equal '()
        (remove-if (lambda (r) (search-test-url-sound-p (fifth r) site)) records))))

(define-test whole-site-pages
  :parent whole-site
  (model:forget-job-runs)
  (let ((directory (uiop:ensure-directory-pathname
                    (format nil "~Awhole-site-~D/" (uiop:temporary-directory) (random 1000000000)))))
    (unwind-protect
         (multiple-value-bind (document report) (model:build-document)
           (let* ((started (get-internal-real-time))
                  (site (html:write-site document report directory :commit "0123456789abcdef" :data nil))
                  (seconds (/ (- (get-internal-real-time) started) internal-time-units-per-second))
                  (pages (html:page-map-pages (html:site-page-map site)))
                  (noted (html:site-report-problems (html:site-site-report site)))
                  (built (model:build-report-problems report)))
             (true (< seconds *whole-site-seconds*) "Writing the pages took ~,1F s." seconds)
             (is equal '() (mapcar (lambda (problem)
                                     (list (html:link-problem-from problem)
                                           (html:link-problem-href problem)
                                           (html:link-problem-reason problem)))
                                   (html:link-problems (html:site-records site))))
             (is equal (sort (mapcar #'html:page-path pages) #'string<)
                 (html:recorded-pages (html:site-records site)))
             (true (every (lambda (page) (probe-file (html:page-file page directory))) pages))
             (true (every (lambda (path) (probe-file (merge-pathnames path directory)))
                          html:*page-assets*))
             (false (probe-file (merge-pathnames "data/" directory)))
             (whole-site-check-search site directory)
             (is equal *whole-site-counts* (html:site-report-counts (html:site-site-report site)))
             ;; The site's unresolved references are the build report's,
             ;; span for span (several references may share one span).
             (flet ((keys (list key-fn)
                      (sort (mapcar (lambda (item) (format nil "~S" (whole-site-span-key
                                                                    (funcall key-fn item))))
                                    list)
                            #'string<)))
               (is equal
                   (keys (remove-if-not (lambda (problem)
                                          (member (model:problem-kind problem)
                                                  *whole-site-target-less-kinds*))
                                        built)
                         #'model:problem-span)
                   (keys (remove :unresolved-reference noted :key #'html:site-problem-kind
                                                             :test-not #'eq)
                         #'html:site-problem-span)))
             (is eq :defects (html:page-kind (car (last pages))))
             (let ((text (uiop:read-file-string (html:page-file (car (last pages)) directory)
                                                :external-format :utf-8)))
               (is = (+ (length built) (length noted))
                   (reduce #'+ (html:defects-groups site)
                           :key (lambda (group) (length (html:defects-group-items group)))))
               (is equal '() (whole-site-unlisted site text)))))
      (uiop:delete-directory-tree directory :validate t :if-does-not-exist :ignore)
      (model:forget-job-runs))))
