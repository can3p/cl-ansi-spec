;;;; tests/html/highlight.lisp
;;;;
;;;; Tests of the Lisp highlighter (src/html/highlight.lisp): the
;;;; tokenizer on its own, then the emitter inside code blocks.

(in-package #:cl-ansi-spec/tests)

(define-test highlight
  :parent html
  :description "The tokenizer, and the spans and links the code blocks get.")

(defun highlight-test-kinds (string &optional state)
  "The (kind text) of each token of STRING that is not a space."
  (loop for (kind . text) in (html:lisp-tokens string state)
        unless (eq kind :space) collect (list kind text)))

(defun highlight-test-visible-text (html)
  "HTML without its tags, with the entities the emitter writes decoded."
  (let ((text (with-output-to-string (s)
                (loop with in-tag = nil
                      for c across html
                      do (cond ((char= c #\<) (setf in-tag t))
                               ((char= c #\>) (setf in-tag nil))
                               ((not in-tag) (write-char c s)))))))
    (dolist (pair '(("&lt;" . "<") ("&gt;" . ">") ("&quot;" . "\"") ("&amp;" . "&")) text)
      (loop for at = (search (car pair) text)
            while at
            do (setf text (concatenate 'string (subseq text 0 at) (cdr pair)
                                       (subseq text (+ at (length (car pair))))))))))

(define-test highlight-tokens
  :parent highlight
  (is equal '((:paren "(") (:symbol "car") (:quote "'") (:paren "(") (:number "1")
              (:number "-4") (:number "1.5") (:number "3/4") (:number "1e3") (:paren "))"))
      (highlight-test-kinds "(car '(1 -4 1.5 3/4 1e3))"))
  (is equal '((:keyword ":test") (:keyword "&rest") (:symbol "-") (:symbol "1+") (:symbol "."))
      (highlight-test-kinds ":test &rest - 1+ ."))
  (is equal '((:quote "#'") (:symbol "car") (:quote "`") (:quote ",@") (:symbol "x") (:quote ",") (:symbol "y"))
      (highlight-test-kinds "#'car `,@x ,y"))
  (is equal '((:symbol "|odd symbol|") (:symbol "after"))
      (highlight-test-kinds "|odd symbol| after"))
  (is equal '((:string "#\\(") (:paren ")") (:string "#\\Space") (:string "#\\a"))
      (highlight-test-kinds "#\\() #\\Space #\\a"))
  (is equal '((:comment "; a (b \"c") (:symbol "d"))
      (highlight-test-kinds (format nil "; a (b \"c~%d"))))

(define-test highlight-state
  :parent highlight
  :description "A string or a block comment open at the end of a chunk
continues in the next; block comments nest."
  (multiple-value-bind (tokens state) (html:lisp-tokens "(f \"abc")
    (is equal '(:string . "\"abc") (car (last tokens)))
    (is eq :string state))
  (multiple-value-bind (tokens state) (html:lisp-tokens "def\\\" (g) \" x" :string)
    (is equal '(:string . "def\\\" (g) \"") (first tokens))
    (is eq nil state))
  (multiple-value-bind (tokens state) (html:lisp-tokens "#| a #| b |# (c)")
    (declare (ignore tokens))
    (is eql 1 state))
  (multiple-value-bind (tokens state) (html:lisp-tokens " |# (c)" 1)
    (is equal '(:comment . " |#") (first tokens))
    (is equal '(:paren . "(") (third tokens))
    (is eq nil state))
  (is equal '((:comment "#| x |#") (:symbol "y")) (highlight-test-kinds "#| x |# y")))

(define-test highlight-total
  :parent highlight
  :description "Any text is cut into tokens that concatenate to it, and
never an error."
  (let ((alphabet (format nil "()\"';#|\\ ,`@:&-+.0123456789abz~%x"))
        (*random-state* (sb-ext:seed-random-state 7)))
    (dotimes (i 300)
      (let ((text (coerce (loop repeat (random 30) collect (char alphabet (random (length alphabet))))
                          'string)))
        (is string= text (apply #'concatenate 'string (mapcar #'cdr (html:lisp-tokens text))))))))

(defun highlight-test-document ()
  "A document whose chapter holds an entry of names mapc and mapcar and a
code block; the document and the block."
  (let ((code (pages-test-node
               :code-block
               :lines (list (pages-test-node :code-line
                                             :content (list " (mapcar #'1+ '(1 2)) "
                                                            (pages-test-node :evaluates-to)
                                                            " (2 3)"))
                            (pages-test-node :code-line :content (list ";; \"open"))
                            (pages-test-node :code-line :content (list "(not-std (x) \"s\" \"multi"))
                            (pages-test-node :code-line :content (list "  more\" :k")))))
        (entry (pages-test-node :dictionary-entry :id "mapcar" :names '("mapc" "mapcar"))))
    (values (pages-test-node :document :version "1"
                             :chapters (list (pages-test-node :chapter :id "C" :number "1" :title '("C")
                                                              :children (list entry code))))
            code)))

(define-test highlight-code-block
  :parent highlight
  (multiple-value-bind (document code) (highlight-test-document)
    (let* ((map (html:build-page-map document))
           (page (html:page-at map "chapters/_43.html"))
           (out (with-output-to-string (stream)
                  (html:render code (html:make-emitter stream "chapters/_43.html" :page page)))))
      (flet ((has (text) (true (search text out) text)))
        (has "<a class=\"tok-std\" href=\"../entries/mapcar.html\">mapcar</a>")
        (has "<span class=\"tok-quote\">#'</span>1+")
        (has "<span class=\"tok-number\">1</span>")
        (has "<span class=\"arrow evaluates-to\">")
        (has "<span class=\"tok-result\"> (2 3)</span>")
        (has "<span class=\"tok-comment\">;; \"open</span>")
        (has "not-std <span class=\"tok-paren\">(</span>x")
        (has "<span class=\"tok-string\">\"s\"</span> <span class=\"tok-string\">\"multi</span>")
        (has "<span class=\"tok-string\">  more\"</span> <span class=\"tok-keyword\">:k</span>"))
      ;; Nothing lost: the text outside the tags is the lines' text, the
      ;; arrow's glyph apart.
      (is string= (format nil " (mapcar #'1+ '(1 2)) → (2 3)~%;; \"open~%(not-std (x) \"s\" \"multi~%  more\" :k~%")
          (highlight-test-visible-text out)))))

(define-test highlight-string
  :parent highlight
  :description "The entry point for fenced blocks: the same spans, the text
exact; with no page, nothing links."
  (let* ((text (format nil "(mapcar #'f \"a~%b\") ; c"))
         (out (with-output-to-string (stream)
                (html:highlight-lisp-string text (html:make-emitter stream "guide.html")))))
    (is string= text (highlight-test-visible-text out))
    (true (search (format nil "<span class=\"tok-string\">\"a~%b\"</span>") out))
    (false (search "<a " out))))
