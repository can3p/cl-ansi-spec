;;;; src/html/report.lisp
;;;;
;;;; The site report (docs/site.md, "The site report"): the problems met
;;;; while the pages are written, each at the node, page and fragment it
;;;; was rendered at, so that the defects page links to it.  A problem
;;;; never stops the build: it is rendered visibly where it stands.

(in-package #:cl-ansi-spec/html)

(define-condition site-error (error)
  ((message :initarg :message :reader site-error-message))
  (:report (lambda (condition stream)
             (write-string (site-error-message condition) stream)))
  (:documentation "A broken invariant of the site, which stops the build: a
dead link in a documentation page, a missing label or text, two pages at
one path.  Unlike a site problem (SITE-PROBLEM), which the page shows
and the defects page lists, it is a fault of the site's own code or
registries, not of the standard's text."))

(defun site-fail (format &rest arguments)
  "Signal a SITE-ERROR with the message FORMAT applied to ARGUMENTS."
  (error 'site-error :message (apply #'format nil format arguments)))

(defparameter *site-problem-kinds*
  '((:unresolved-reference "A reference whose target is unresolved,
rendered as its text, not as a link; its message is the build report's
reason for it.")
    (:unrendered "A node of a kind no renderer is defined for, rendered
by the fallback, which names its kind and renders its children.")
    (:duplicate-fragment "A node whose fragment another node of the same
page already has, given a numbered suffix: two nodes of one target kind
that share an id."))
  "The kinds of problem of the site report, each with its description,
in the order the defects page lists them (after the build report's).")

(defstruct (site-problem (:constructor make-site-problem
                             (kind node page fragment message)))
  "A problem of the site report: its KIND (one of *SITE-PROBLEM-KINDS*),
the NODE concerned (or NIL), the site path of the PAGE it was rendered
on, the FRAGMENT of the element that shows it there, and its MESSAGE."
  (kind nil :type keyword :read-only t)
  (node nil :read-only t)
  (page "" :type string :read-only t)
  (fragment "" :type string :read-only t)
  (message "" :type string :read-only t))

(defun site-problem-span (problem)
  "The span of PROBLEM's node, or NIL."
  (let ((node (site-problem-node problem)))
    (and node (node-span node))))

(defstruct (site-report (:constructor make-site-report ()))
  "The problems noted while a site was written, newest first in NOTED
(SITE-REPORT-PROBLEMS gives them in order), and the COUNT of fragments
it gave."
  (noted '() :type list)
  (count 0 :type integer))

(defun site-report-problems (report)
  "The problems of REPORT, in the order they were noted."
  (reverse (site-report-noted report)))

(defun note-site-problem (emitter kind node message &key fragment)
  "Note a problem of KIND (one of *SITE-PROBLEM-KINDS*) at NODE, with
MESSAGE, in the site report of EMITTER, on the page it writes, and
return the fragment that locates it there: FRAGMENT when given (the
element already has an id), else a fresh defect-<n>, numbered in the
order problems are noted, which the caller puts on the element it
writes."
  (unless (assoc kind *site-problem-kinds*)
    (error "Unknown site problem kind ~S." kind))
  (let* ((report (emitter-report emitter))
         (fragment (or fragment
                       (format nil "defect-~D" (incf (site-report-count report))))))
    (push (make-site-problem kind node (emitter-path emitter) fragment message)
          (site-report-noted report))
    fragment))

(defun site-report-counts (report)
  "The number of problems of REPORT by kind: an alist (kind . count), in
the order of *SITE-PROBLEM-KINDS*, kinds without a problem left out."
  (loop for (kind) in *site-problem-kinds*
        for count = (count kind (site-report-noted report) :key #'site-problem-kind)
        when (plusp count)
          collect (cons kind count)))
