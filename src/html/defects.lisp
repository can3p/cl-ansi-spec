;;;; src/html/defects.lisp
;;;;
;;;; The page kind of defects.html (docs/site.md, "Sources and defects"):
;;;; every known defect, from the build report and the site report, so
;;;; that the list can shrink to zero: the counts by kind, then one
;;;; section per kind, each item its message, its file:line and a link to
;;;; the place on the site where it is rendered when it has one.  Written
;;;; last, when both reports are complete.

(in-package #:cl-ansi-spec/html)

(defparameter *defects-labels*
  '((:title . "Known defects")
    (:build . "Build report")
    (:site . "Site report")
    (:kind . "Kind")
    (:count . "Count")
    (:total . "Total")
    (:rendered . "rendered here")
    (:no-message . "(no message)"))
  "The words of defects.html that the model and the reports do not give.")

(defun defects-label (key)
  "The label of KEY in *DEFECTS-LABELS*."
  (or (cdr (assoc key *defects-labels*))
      (site-fail "No defects label for ~S." key)))

(defparameter *defects-introduction*
  "Every problem met while the model was built from the sources and the
pages were written is listed here, and shown on the page where it stands.
None stops the build; each disappears when the sources are patched or the
parser is fixed.")

(defparameter *defects-rendered-kinds* '(:unresolved-reference :unresolved-term :ambiguous-reference)
  "The kinds of the build report whose problem is at a reference the
site renders as unresolved: the item links to the site report's problem
at the same span.")

;;; The groups

(defstruct (defects-group (:constructor make-defects-group (origin kind description items)))
  "The problems of one KIND of one ORIGIN (:BUILD or :SITE), with the
kind's DESCRIPTION; ITEMS are MODEL:PROBLEMs or SITE-PROBLEMs in order."
  origin kind description items)

(defun defects-group-id (group)
  "The fragment of GROUP's section: build-<kind> or site-<kind>."
  (format nil "~(~A-~A~)" (defects-group-origin group) (defects-group-kind group)))

(defun defects-groups (site)
  "The groups of SITE's reports: the build report's kinds in the order of
MODEL:*PROBLEM-KINDS*, then the site report's, each kind even without a
problem, so the page shows what has already shrunk to zero."
  (let ((build (and (site-build-report site)
                    (model:build-report-problems (site-build-report site))))
        (noted (site-report-problems (site-site-report site))))
    (append
     (loop for (kind description) in model:*problem-kinds*
           collect (make-defects-group :build kind description
                                       (remove kind build :key #'model:problem-kind :test-not #'eq)))
     (loop for (kind description) in *site-problem-kinds*
           collect (make-defects-group :site kind description
                                       (remove kind noted :key #'site-problem-kind :test-not #'eq))))))

(defun defects-same-span-p (a b)
  "True when the spans A and B (or NIL) are the same place."
  (and a b
       (equal (span-file a) (span-file b))
       (eql (model:span-start a) (model:span-start b))))

(defun defects-rendered-place (problem site-problems)
  "The site report's problem PROBLEM, a problem of the build report, is
rendered as, or NIL."
  (and (member (model:problem-kind problem) *defects-rendered-kinds*)
       (find-if (lambda (candidate)
                  (and (eq (site-problem-kind candidate) :unresolved-reference)
                       (defects-same-span-p (model:problem-span problem)
                                            (site-problem-span candidate))))
                site-problems)))

;;; Writing

(defun defects-span-text (span)
  "SPAN as file:line, or NIL."
  (and span (format nil "~A:~D" (span-file span) (span-line span))))

(defun defects-write-place (emitter page place)
  "Write the link to the site report's problem PLACE, from PAGE."
  (emit-text emitter " · ")
  (emit-element emitter :a
                (list :class "defect-place"
                      :href (relative-url (page-path page) (site-problem-page place)
                                          (site-problem-fragment place)))
                (defects-label :rendered)))

(defun defects-write-item (emitter page problem site-problems)
  "Write the list item of PROBLEM, of either report."
  (multiple-value-bind (message span place)
      (if (typep problem 'site-problem)
          (values (site-problem-message problem) (site-problem-span problem) problem)
          (values (model:problem-message problem) (model:problem-span problem)
                  (defects-rendered-place problem site-problems)))
    (with-element (emitter :li)
      (emit-text emitter (if (plusp (length message))
                             message
                             (defects-label :no-message)))
      (let ((where (defects-span-text span)))
        (when where
          (emit-text emitter " ")
          (emit-element emitter :code '(:class "defect-span") where)))
      (when place
        (defects-write-place emitter page place)))))

(defun defects-write-counts (emitter groups)
  "Write the table of the number of problems by kind, each kind linking
its section, and the total."
  (with-element (emitter :table :class "defect-counts")
    (with-element (emitter :thead)
      (with-element (emitter :tr)
        (emit-element emitter :th '() (defects-label :kind))
        (emit-element emitter :th '() (defects-label :count))))
    (with-element (emitter :tbody)
      (dolist (group groups)
        (with-element (emitter :tr)
          (with-element (emitter :td)
            (emit-element emitter :a (list :href (format nil "#~A" (defects-group-id group)))
                          (format nil "~(~A~) (~A)" (defects-group-kind group)
                                  (defects-label (defects-group-origin group)))))
          (emit-element emitter :td '() (length (defects-group-items group))))))
    (with-element (emitter :tfoot)
      (with-element (emitter :tr)
        (emit-element emitter :th '() (defects-label :total))
        (emit-element emitter :td '()
                      (reduce #'+ groups :key (lambda (group) (length (defects-group-items group)))))))))

(defun defects-write-group (emitter page group site-problems)
  "Write the section of GROUP."
  (with-element (emitter :section :class "defect-kind" :id (defects-group-id group))
    (emit-element emitter :h2 '()
                  (format nil "~(~A~) (~A)" (defects-group-kind group)
                          (defects-label (defects-group-origin group))))
    (emit-element emitter :p '() (substitute #\Space #\Newline (defects-group-description group)))
    (if (defects-group-items group)
        (with-element (emitter :ol)
          (dolist (problem (defects-group-items group))
            (defects-write-item emitter page problem site-problems)))
        (emit-element emitter :p '() (navigation-label :none)))))

(define-page-kind :defects (page emitter)
  (let* ((site (emitter-site emitter))
         (groups (defects-groups site))
         (site-problems (site-report-problems (site-site-report site))))
    (with-element (emitter :article :class "defects")
      (emit-element emitter :h1 '() (defects-label :title))
      (emit-element emitter :p '() (substitute #\Space #\Newline *defects-introduction*))
      (defects-write-counts emitter groups)
      (dolist (group groups)
        (defects-write-group emitter page group site-problems)))))
