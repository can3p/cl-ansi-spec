;;;; tests/html/report.lisp
;;;;
;;;; Tests of the site report: fresh defect fragments in the order
;;;; problems are noted, given fragments, counts by kind.

(in-package #:cl-ansi-spec/tests)

(define-test site-report
  :parent html
  :description "The site report and NOTE-SITE-PROBLEM.")

(define-test site-report-notes
  :parent site-report
  (let* ((report (html:make-site-report))
         (node (model:make-node :param :name "x" :span (test-span 7 0 1 "a.tex")))
         (emitter (html:make-emitter (make-broadcast-stream) "entries/x.html" :report report)))
    (is string= "defect-1" (html:note-site-problem emitter :unrendered node "First."))
    (is string= "sec-a-2" (html:note-site-problem emitter :duplicate-fragment node "Given."
                                                  :fragment "sec-a-2"))
    (is string= "defect-2" (html:note-site-problem emitter :unresolved-reference nil "Third."))
    (is string= "defect-3" (html:note-site-problem emitter :unrendered nil "Fourth."))
    (fail (html:note-site-problem emitter :no-such-kind nil "No."))
    (let ((problems (html:site-report-problems report)))
      (is equal '(:unrendered :duplicate-fragment :unresolved-reference :unrendered)
          (mapcar #'html:site-problem-kind problems))
      (is equal '("defect-1" "sec-a-2" "defect-2" "defect-3")
          (mapcar #'html:site-problem-fragment problems))
      (is string= "entries/x.html" (html:site-problem-page (first problems)))
      (is string= "First." (html:site-problem-message (first problems)))
      (is = 7 (span-line (html:site-problem-span (first problems))))
      (false (html:site-problem-span (third problems))))
    (is equal '((:unresolved-reference . 1) (:unrendered . 2) (:duplicate-fragment . 1))
        (html:site-report-counts report))))
