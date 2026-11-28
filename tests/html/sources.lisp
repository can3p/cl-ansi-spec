;;;; tests/html/sources.lisp
;;;;
;;;; Tests of sources.html on the real patch set: the provenance facts,
;;;; every patch in order with its reason, files, digest, copy and diff,
;;;; and every href sound once the patch copies are recorded.

(in-package #:cl-ansi-spec/tests)

(define-test sources-page
  :parent html
  :description "sources.html: the provenance facts and the patch list.")

(defun sources-test-text (&optional (commit "0123456789abcdef0123"))
  "sources.html of a small site at COMMIT, the patch copies recorded,
and the site."
  (let ((site (html:make-site (pages-test-document) :commit commit)))
    (dolist (patch (cl-ansi-spec/patch:patch-set-patches (cl-ansi-spec/patch:current-patch-set)))
      (html:record-file (html:site-records site) (html:sources-patch-path (cl-ansi-spec/patch:patch-name patch))))
    (values (with-output-to-string (stream)
              (html:write-page (html:page-at (html:site-page-map site) "sources.html") site stream))
            site)))

(define-test sources-page-provenance
  :parent sources-page
  (let ((text (sources-test-text)))
    (loop for key in '(:repository :commit :date :archive :archive-path :notice)
          do (true (search (html:provenance-fact key) text) "~S is stated." key))
    (true (search "<a href=\"https://github.com/LispLang/ansi-spec\">" text))
    (true (search "href=\"https://github.com/can3p/cl-ansi-spec/tree/0123456789abcdef0123/spec/tex\"" text))))

(define-test sources-page-unknown-commit
  :parent sources-page
  (let ((text (sources-test-text nil)))
    (false (search "/tree/" text))
    (true (search "<code>unknown</code>" text))))

(define-test sources-page-patches
  :parent sources-page
  :description "Every patch of the set, in order, with its parts."
  (let* ((set (cl-ansi-spec/patch:current-patch-set))
         (patches (cl-ansi-spec/patch:patch-set-patches set)))
    (multiple-value-bind (text site) (sources-test-text)
      (true patches)
      (is = (length patches) (test-count-matches "<article class=\"patch\"" text))
      (let ((last-position -1))
        (dolist (patch patches)
          (let ((position (search (format nil "id=\"patch-~A\"" (subseq (cl-ansi-spec/patch:patch-name patch) 0 4)) text)))
            (true (and position (> position last-position)))
            (setf last-position (or position last-position)))))
      (loop for patch in patches
            for (name digest) in (cl-ansi-spec/patch:applied-patches set)
            do (true (search digest text))
               (true (search (format nil "href=\"data/patches/~A\"" name) text))
               (true (search (html:sources-patch-text name) (test-unescape text))))
      (is = (length patches) (test-count-matches "<details>" text))
      (is equal '() (remove-if-not (lambda (problem) (search "data/patches" (html:link-problem-href problem)))
                                   (html:link-problems (html:site-records site)))
          "The patch copies are sound; the pages the shell links are not written here."))))

(defun test-count-matches (part text)
  "The number of occurrences of PART in TEXT."
  (loop for start = (search part text) then (search part text :start2 (1+ start))
        while start count t))

(defun test-replace-all (old new text)
  "TEXT with every OLD replaced by NEW."
  (with-output-to-string (out)
    (loop with start = 0
          for position = (search old text :start2 start)
          do (write-string text out :start start :end (or position (length text)))
          while position
          do (write-string new out)
             (setf start (+ position (length old))))))

(defun test-unescape (text)
  "TEXT with the emitter's three escapes undone."
  (test-replace-all "&amp;" "&" (test-replace-all "&gt;" ">" (test-replace-all "&lt;" "<" text))))
