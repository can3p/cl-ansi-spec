;;;; tests/export/lisp-guide.lisp
;;;;
;;;; The examples of docs/guide/lisp.md run against the export
;;;; (docs/site.md, "Documentation pages"): the guide's lisp blocks are
;;;; evaluated in a fresh package, then each CL-USER> line of its
;;;; lisp-repl blocks is evaluated with the export's directory in place of
;;;; #p"build/export/" and its printed result compared with the lines the
;;;; guide shows.  CHECK-LISP-GUIDE is called with the directory of the
;;;; whole export by the whole-spec export test (whose model it reuses).

(in-package #:cl-ansi-spec/tests)

(defparameter *lisp-guide-file* "docs/guide/lisp.md"
  "The guide whose examples are checked.")

(defparameter *lisp-guide-export-directory* "#p\"build/export/\""
  "The text of the guide's examples that names the export's directory.")

(defparameter *lisp-guide-prompt* "CL-USER> "
  "The prompt that starts an input line of a lisp-repl block.")

(defun lisp-guide-blocks ()
  "The fenced blocks of the guide, each (INFO TEXT)."
  (html:markdown-code-blocks
   (html:read-markdown-file (asdf:system-relative-pathname "cl-ansi-spec" *lisp-guide-file*)
                            :file *lisp-guide-file*)))

(defun lisp-guide-block-kind (info)
  "The kind of a block of INFO: :LISP (evaluated), :REPL (checked) or NIL
(an excerpt, shell, plain text: left alone)."
  (let ((words (uiop:split-string info :separator " ")))
    (cond ((member "excerpt" words :test #'string=) nil)
          ((string= (first words) "lisp") :lisp)
          ((string= (first words) "lisp-repl") :repl))))

(defun lisp-guide-read-forms (text package)
  "The forms of TEXT, read in PACKAGE."
  (let ((*package* package) (*read-eval* nil))
    (with-input-from-string (stream text)
      (loop for form = (read stream nil stream)
            until (eq form stream)
            collect form))))

(defun lisp-guide-repl-steps (text)
  "The steps of the lisp-repl block TEXT: each (INPUT EXPECTED), the text
after a prompt and the lines that follow it up to the next prompt."
  (let ((steps '()))
    (dolist (line (uiop:split-string text :separator '(#\Newline)))
      (if (uiop:string-prefix-p *lisp-guide-prompt* line)
          (push (list (subseq line (length *lisp-guide-prompt*)) '()) steps)
          (push line (second (first steps)))))
    (mapcar (lambda (step)
              (list (first step) (format nil "~{~A~^~%~}" (reverse (second step)))))
            (nreverse steps))))

(defun lisp-guide-printed (value package)
  "VALUE as the guide prints it: PRIN1, standard syntax, pretty."
  (let ((*package* package))
    (with-standard-io-syntax
      (let ((*package* package) (*print-pretty* t))
        (prin1-to-string value)))))

(defun lisp-guide-substitute (text directory)
  "TEXT with the guide's export directory replaced by DIRECTORY."
  (let ((start (search *lisp-guide-export-directory* text)))
    (if start
        (concatenate 'string (subseq text 0 start) (format nil "#p~S" (namestring directory))
                     (subseq text (+ start (length *lisp-guide-export-directory*))))
        text)))

(defun check-lisp-guide (directory)
  "Evaluate the guide's examples against the export written under
DIRECTORY, a pathname, and check what it shows."
  (let ((package (make-package (format nil "LISP-GUIDE-~D" (random 1000000000)) :use '(:cl)))
        (warnings '()) (evaluated 0) (checked 0))
    (unwind-protect
         (handler-bind ((warning (lambda (warning)
                                   (push (princ-to-string warning) warnings)
                                   (muffle-warning warning))))
           (dolist (block (lisp-guide-blocks))
             (destructuring-bind (info text) block
               (ecase (lisp-guide-block-kind info)
                 ((nil))
                 (:lisp
                  (dolist (form (lisp-guide-read-forms text package))
                    (let ((*package* package)) (eval form))
                    (incf evaluated)))
                 (:repl
                  (loop for (input expected) in (lisp-guide-repl-steps text)
                        do (let* ((form (first (lisp-guide-read-forms
                                                (lisp-guide-substitute input directory) package)))
                                  (value (let ((*package* package)) (eval form))))
                             (is equal expected (lisp-guide-printed value package)
                                 "~A~A" *lisp-guide-prompt* input)
                             (incf checked)))))))
           (true (plusp evaluated) "The guide defines nothing.")
           (true (plusp checked) "The guide checks nothing.")
           (is equal '() warnings "the guide's code warns"))
      (delete-package package))))

(define-test lisp-guide-blocks
  :parent exports
  :description "The guide's blocks are told apart by their info string."
  (is eq :lisp (lisp-guide-block-kind "lisp"))
  (is eq :repl (lisp-guide-block-kind "lisp-repl"))
  (is eq nil (lisp-guide-block-kind "lisp excerpt"))
  (is eq nil (lisp-guide-block-kind "sh"))
  (is equal '(("(+ 1 2)" "3") ("x" "1
2"))
      (lisp-guide-repl-steps (format nil "CL-USER> (+ 1 2)~%3~%CL-USER> x~%1~%2")))
  (is equal "#p\"/tmp/x/\" 1"
      (lisp-guide-substitute "#p\"build/export/\" 1" #p"/tmp/x/")))
