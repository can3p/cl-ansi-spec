;;;; src/html/highlight.lisp
;;;;
;;;; Build-time syntax highlighting of Lisp code (docs/site.md, "Blocks",
;;;; "Highlighting"): a pure tokenizer, then an emitter that writes the
;;;; tokens as spans and links the standard's own symbols to their
;;;; entries.  No JavaScript.  The tokenizer is total: any text, Lisp or
;;;; not, is cut into tokens whose texts concatenate to the text.

(in-package #:cl-ansi-spec/html)

;;; The tokenizer

(defun highlight-whitespace-p (char)
  "True when CHAR is whitespace to the highlighter: a space, tab, newline,
return, page or no-break space."
  (member char '(#\Space #\Tab #\Newline #\Return #\Page #\No-break_space)))

(defun highlight-delimiter-p (char)
  "True when CHAR ends an atom."
  (or (member char '(#\( #\) #\" #\' #\` #\, #\;))
      (highlight-whitespace-p char)))

(defun highlight-number-p (atom)
  "True when the string ATOM reads as a number: an integer, a decimal
with an optional exponent, or a ratio, each with an optional sign."
  (let ((i 0) (n (length atom)))
    (labels ((digits ()
               (let ((start i))
                 (loop while (and (< i n) (digit-char-p (char atom i))) do (incf i))
                 (- i start)))
             (peek (chars) (and (< i n) (find (char atom i) chars))))
      (when (peek "+-") (incf i))
      (let ((whole (digits)))
        (cond ((and (peek "/") (plusp whole))
               (incf i)
               (and (plusp (digits)) (= i n)))
              (t
               (let ((fraction 0))
                 (when (peek ".")
                   (incf i)
                   (setf fraction (digits)))
                 (when (and (plusp (+ whole fraction)) (peek "esfdlESFDL"))
                   (incf i)
                   (when (peek "+-") (incf i))
                   (unless (plusp (digits)) (return-from highlight-number-p nil)))
                 (and (plusp (+ whole fraction)) (= i n)))))))))

(defun highlight-atom-kind (atom)
  "The kind of the atom ATOM: :keyword, :number or :symbol."
  (cond ((char= (char atom 0) #\|) :symbol)
        ((and (char= (char atom 0) #\:) (> (length atom) 1)) :keyword)
        ((and (char= (char atom 0) #\&) (> (length atom) 1)) :keyword)
        ((highlight-number-p atom) :number)
        (t :symbol)))

(defun highlight-scan-string (string start)
  "The end of the string whose body begins at START and the state after
it: NIL when the closing quote was found, else :STRING."
  (let ((n (length string)) (i start))
    (loop
      (when (>= i n) (return (values n :string)))
      (case (char string i)
        (#\\ (incf i 2))
        (#\" (return (values (1+ i) nil)))
        (t (incf i))))))

(defun highlight-scan-comment (string start depth)
  "The end of the block comment whose body begins at START, at nesting
DEPTH, and the depth after it: NIL when it closed."
  (let ((n (length string)) (i start))
    (loop
      (when (>= i n) (return (values n depth)))
      (let ((char (char string i))
            (next (and (< (1+ i) n) (char string (1+ i)))))
        (cond ((and (char= char #\|) (eql next #\#))
               (incf i 2)
               (when (zerop (decf depth)) (return (values i nil))))
              ((and (char= char #\#) (eql next #\|)) (incf i 2) (incf depth))
              (t (incf i)))))))

(defun highlight-scan-atom (string start)
  "The end of the atom beginning at START: a run of non-delimiters, with
a backslash taking the next character and bars quoting up to the next."
  (let ((n (length string)) (i start))
    (loop while (and (< i n) (or (= i start) (not (highlight-delimiter-p (char string i)))))
          do (case (char string i)
               (#\\ (incf i 2))
               (#\| (let ((close (position #\| string :start (1+ i))))
                      (setf i (if close (1+ close) n))))
               (t (incf i))))
    (min i n)))

(defun highlight-scan-character (string start)
  "The end of the character token #\\x at START (the `#'): the character
after the backslash, and for a letter or digit its constituent tail."
  (let* ((n (length string)) (i (min n (+ start 3))))
    (when (and (> i (+ start 2)) (alphanumericp (char string (+ start 2))))
      (loop while (and (< i n) (or (alphanumericp (char string i)) (find (char string i) "-_")))
            do (incf i)))
    i))

(defun lisp-tokens (string &optional state)
  "Cut STRING into tokens, starting in STATE: NIL (code), :STRING
(inside a string) or an integer (inside a #| |# comment of that
depth).  Return the list of tokens, each (KIND . TEXT), KIND one of
:paren :string :comment :keyword :number :quote :symbol :space, and the
state at the end of STRING, to carry to the next chunk.  Total: no
input is an error, and the texts concatenate to STRING."
  (let ((tokens '()) (i 0) (n (length string)))
    (labels ((token (kind end)
               (push (cons kind (subseq string i end)) tokens)
               (setf i end)))
      (loop while (< i n)
            do (let ((char (char string i))
                     (next (and (< (1+ i) n) (char string (1+ i)))))
                 (cond
                   ((eq state :string)
                    (multiple-value-bind (end after) (highlight-scan-string string i)
                      (token :string end)
                      (setf state after)))
                   ((integerp state)
                    (multiple-value-bind (end after) (highlight-scan-comment string i state)
                      (token :comment end)
                      (setf state after)))
                   ((highlight-whitespace-p char)
                    (token :space (or (position-if-not #'highlight-whitespace-p string :start i) n)))
                   ((char= char #\;)
                    (token :comment (or (position #\Newline string :start i) n)))
                   ((find char "()")
                    (token :paren (or (position-if-not (lambda (c) (find c "()")) string :start i) n)))
                   ((char= char #\")
                    (multiple-value-bind (end after) (highlight-scan-string string (1+ i))
                      (token :string end)
                      (setf state after)))
                   ((find char "'`") (token :quote (1+ i)))
                   ((char= char #\,) (token :quote (if (member next '(#\@ #\.)) (+ i 2) (1+ i))))
                   ((and (char= char #\#) (eql next #\|))
                    (multiple-value-bind (end after) (highlight-scan-comment string (+ i 2) 1)
                      (token :comment end)
                      (setf state after)))
                   ((and (char= char #\#) (eql next #\\))
                    (token :string (highlight-scan-character string i)))
                   ((and (char= char #\#) (find next "'(:+-.cC"))
                    (token :quote (+ i 2)))
                   ((and (char= char #\#) (find next "xXbBoO"))
                    (let ((end (highlight-scan-atom string i)))
                      (token (if (> end (+ i 2)) :number :symbol) end)))
                   (t
                    (let ((end (highlight-scan-atom string i)))
                      (token (highlight-atom-kind (subseq string i end)) end)))))))
    (values (nreverse tokens) state)))

;;; The standard's symbols

(defvar *highlight-entry-tables* (make-hash-table :test 'eq :weakness :key)
  "For each page map, the table from a lower-case name of a dictionary
entry to the entry's node.")

(defun highlight-entry-table (map)
  "The names of the dictionary entries of MAP, each to its node."
  (or (gethash map *highlight-entry-tables*)
      (setf (gethash map *highlight-entry-tables*)
            (let ((table (make-hash-table :test 'equal)))
              (maphash (lambda (key node)
                         (when (eq (car key) :entry)
                           (dolist (name (node-field-value node :names))
                             (setf (gethash (string-downcase name) table) node))))
                       (page-map-targets map))
              table))))

(defun highlight-entry-href (symbol-name emitter)
  "The relative URL of the entry that SYMBOL-NAME names, from the page
EMITTER writes, or NIL: no page, no such entry or no place for it."
  (let* ((page (emitter-page emitter))
         (map (and page (page-map page)))
         (node (and map (gethash (string-downcase symbol-name) (highlight-entry-table map)))))
    (and node (href-to node page))))

;;; The emitter

(defparameter *highlight-classes*
  '((:paren . "tok-paren") (:string . "tok-string") (:comment . "tok-comment")
    (:keyword . "tok-keyword") (:number . "tok-number") (:quote . "tok-quote"))
  "The class of the span of each token kind that has one.  A symbol is
plain text, or a link of class tok-std to its entry; a space is text.")

(defun highlight-emit-token (token emitter)
  "Write TOKEN, a (KIND . TEXT): in the span of its class, as a link for a
symbol the standard defines, else as plain text."
  (destructuring-bind (kind . text) token
    (let ((class (cdr (assoc kind *highlight-classes*)))
          (href (and (eq kind :symbol) (highlight-entry-href text emitter))))
      (cond (class (emit-element emitter :span (list :class class) text))
            (href (emit-element emitter :a (list :class "tok-std" :href href) text))
            (t (emit-text emitter text))))))

(defun highlight-write (string emitter &optional state)
  "Write STRING, tokenized from STATE, with EMITTER; return the state at
its end."
  (multiple-value-bind (tokens after) (lisp-tokens string state)
    (dolist (token tokens) (highlight-emit-token token emitter))
    after))

(defun highlight-lisp-string (string emitter)
  "Write the Lisp text STRING (a fenced block of a Markdown page) with
EMITTER: the spans and links of a code block, the text exactly.  The
caller opens the pre and code elements."
  (highlight-write string emitter)
  (values))

(defparameter *highlight-arrow-kinds*
  '(:evaluates-to :may-evaluate-to :does-not-evaluate-to)
  "The inline kinds after which the rest of a code line is a result.")

(defun highlight-code-line (line emitter state)
  "Write the code line LINE with EMITTER, its text highlighted from
STATE; return the state at its end.  An inline node is rendered as it
always is and breaks the token it stands in; the state (an open string
or comment) flows across it.  After an arrow of
*HIGHLIGHT-ARROW-KINDS* the rest of the line is a result: rendered
plainly in a span.tok-result, not tokenized, and the state is left
unchanged."
  (let ((items (and (typep line 'node) (eq (node-kind line) :code-line)
                    (node-field-value line :content))))
    (if (not (and (typep line 'node) (eq (node-kind line) :code-line)))
        (render line emitter)
        (loop for tail on items
              for item = (car tail)
              do (cond ((stringp item) (setf state (highlight-write item emitter state)))
                       ((and (typep item 'node) (member (node-kind item) *highlight-arrow-kinds*))
                        (render item emitter)
                        (when (cdr tail)
                          (with-element (emitter :span :class "tok-result")
                            (render (cdr tail) emitter)))
                        (return))
                       (t (render item emitter)))))
    state))
