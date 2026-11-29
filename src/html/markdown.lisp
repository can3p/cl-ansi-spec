;;;; src/html/markdown.lisp
;;;;
;;;; A reader for the Markdown subset the project's docs use, and its
;;;; rendering through the emitter (docs/site.md, "Documentation pages").
;;;; The reader makes a small AST; a construct outside the subset is an
;;;; error naming the file and the line, so that the docs stay in it.
;;;;
;;;; Blocks (lists): (:heading LEVEL INLINES ID), (:paragraph INLINES),
;;;; (:list ORDERED START TIGHT ITEMS) with each item a list of blocks,
;;;; (:code INFO TEXT), (:quote BLOCKS), (:table ALIGNS HEADER ROWS) with
;;;; each cell a list of inlines.  Inlines: a string, (:code TEXT),
;;;; (:strong INLINES), (:em INLINES), (:link INLINES HREF), (:break).

(in-package #:cl-ansi-spec/html)

(define-condition markdown-error (error)
  ((file :initarg :file :reader markdown-error-file)
   (line :initarg :line :reader markdown-error-line)
   (detail :initarg :detail :reader markdown-error-detail))
  (:report (lambda (condition stream)
             (format stream "~A:~D: ~A" (markdown-error-file condition)
                     (markdown-error-line condition) (markdown-error-detail condition))))
  (:documentation "A construct of a Markdown file outside the supported subset."))

(defvar *markdown-file* "markdown"
  "The name of the file being read, for MARKDOWN-ERROR.")

(defvar *markdown-line* 1
  "The line of the block being read, for MARKDOWN-ERROR.")

(defun markdown-fail (format &rest arguments)
  "Signal a MARKDOWN-ERROR at *MARKDOWN-LINE*."
  (error 'markdown-error :file *markdown-file* :line *markdown-line*
                         :detail (apply #'format nil format arguments)))

;;; Lines

(defstruct (md-line (:constructor md-line (number text)))
  "A line of the source: its NUMBER (from 1) and its TEXT."
  (number 0 :type fixnum :read-only t)
  (text "" :type string :read-only t))

(defun md-blank-p (line)
  "True when the MD-LINE holds nothing but spaces and tabs."
  (every (lambda (char) (member char '(#\Space #\Tab))) (md-line-text line)))

(defun md-indent (text)
  "The number of leading spaces of TEXT."
  (or (position #\Space text :test-not #'char=) (length text)))

(defun md-split-lines (string)
  "The lines of STRING as MD-LINEs, numbered from 1."
  (let ((number 0))
    (mapcar (lambda (text) (md-line (incf number) (string-right-trim '(#\Return) text)))
            (uiop:split-string string :separator '(#\Newline)))))

;;; Block starts

(defun md-fence-info (text)
  "The info string of TEXT when it opens a fenced block (``` at column 0),
\"\" when it has none; NIL when TEXT is not a fence."
  (and (uiop:string-prefix-p "```" text)
       (let ((info (string-trim " " (subseq text 3))))
         (when (find #\` info)
           (markdown-fail "unsupported: a code span opening a line with three backticks"))
         info)))

(defun md-heading-parts (text)
  "(values LEVEL TITLE) when TEXT is an ATX heading, else NIL."
  (let ((level (or (position #\# text :test-not #'char=) 0)))
    (when (and (<= 1 level 6) (> (length text) level) (char= (char text level) #\Space))
      (values level (string-trim " #" (subseq text level))))))

(defun md-list-marker (text)
  "(values INDENT ORDERED NUMBER CONTENT-COLUMN REST) when TEXT starts a
list item, else NIL."
  (let* ((indent (md-indent text))
         (marker-end (and (< indent (length text))
                          (let ((char (char text indent)))
                            (cond ((member char '(#\- #\* #\+)) (1+ indent))
                                  ((digit-char-p char)
                                   (let ((end (position-if-not #'digit-char-p text :start indent)))
                                     (and end (char= (char text end) #\.) (1+ end)))))))))
    (when (and marker-end (< marker-end (length text)) (char= (char text marker-end) #\Space))
      (let ((content (position #\Space text :start marker-end :test-not #'char=)))
        (when content
          (values indent (digit-char-p (char text indent))
                  (and (digit-char-p (char text indent))
                       (parse-integer text :start indent :end (1- marker-end)))
                  content (subseq text content)))))))

(defun md-thematic-break-p (text)
  "True when TEXT is a thematic break: three or more of one of - * _ =
\(and nothing else, spaces apart)."
  (let ((trimmed (string-trim " " text)))
    (and (>= (length trimmed) 3)
         (member (char trimmed 0) '(#\- #\* #\_ #\=))
         (every (lambda (char) (char= char (char trimmed 0))) trimmed))))

(defun md-table-row-p (text)
  "True when TEXT is a row of a table: it starts with a pipe."
  (uiop:string-prefix-p "|" text))

(defun md-block-start-p (text)
  "True when TEXT starts a block that may interrupt a paragraph."
  (or (md-fence-info text) (md-heading-parts text) (uiop:string-prefix-p ">" text)
      (md-list-marker text) (md-table-row-p text)))

(defun md-check-line (text first)
  "Fail for TEXT, a line of a paragraph (its FIRST line or not), when it is
a construct outside the subset."
  (cond ((md-thematic-break-p text) (markdown-fail "unsupported: thematic break or setext heading"))
        ((and first (>= (md-indent text) 4))
         (markdown-fail "unsupported: indented code block"))
        ((and first (uiop:string-prefix-p "<" text) (md-html-start-p text 0))
         (markdown-fail "unsupported: raw HTML"))))

;;; Inlines

(defun md-slug (text)
  "TEXT as an id: lower case words of letters and digits joined by hyphens."
  (let ((out (make-string-output-stream)) (pending nil))
    (loop for char across text
          do (cond ((alphanumericp char)
                    (when pending (write-char #\- out))
                    (setf pending nil)
                    (write-char (char-downcase char) out))
                   (t (setf pending (or pending t)))))
    (let ((slug (get-output-stream-string out)))
      (if (plusp (length slug)) slug "section"))))

(defun md-skip-code (string position)
  "The position after the code span starting at POSITION in STRING, or
NIL when it never closes."
  (let* ((run (- (or (position #\` string :start position :test-not #'char=) (length string))
                 position))
         (from (+ position run)))
    (loop for open = (position #\` string :start from)
          while open
          do (let ((end (or (position #\` string :start open :test-not #'char=) (length string))))
               (when (= (- end open) run) (return end))
               (setf from end)))))

(defun md-find-closer (string start delimiter)
  "The position of the first DELIMITER (a string of * or _) at or after
START that closes emphasis: not inside a code span, preceded by a
non-space; for _ also followed by a non-alphanumeric."
  (let ((length (length delimiter)) (i start))
    (loop while (< i (length string))
          do (let ((char (char string i)))
               (cond ((char= char #\`)
                      (let ((end (md-skip-code string i)))
                        (setf i (or end (1+ i)))))
                     ((and (char= char #\\) (< (1+ i) (length string))) (incf i 2))
                     ;; A run of two or more is strong emphasis, never the
                     ;; closer of a single delimiter.
                     ((and (= length 1) (char= char (char delimiter 0))
                           (< (1+ i) (length string)) (char= (char string (1+ i)) char))
                      (setf i (or (position char string :start i :test-not #'char=)
                                  (length string))))
                     ((and (uiop:string-prefix-p delimiter (subseq string i))
                           (> i start)
                           (not (member (char string (1- i)) '(#\Space #\Newline)))
                           (or (char= (char delimiter 0) #\*)
                               (let ((after (+ i length)))
                                 (or (>= after (length string))
                                     (not (alphanumericp (char string after)))))))
                      (return-from md-find-closer i))
                     (t (incf i)))))
    nil))

(defun md-find-bracket (string start)
  "The position of the ] closing the [ at START, or NIL."
  (let ((depth 0) (i start))
    (loop while (< i (length string))
          do (let ((char (char string i)))
               (case char
                 (#\` (setf i (or (md-skip-code string i) (1+ i))))
                 (#\\ (incf i 2))
                 (#\[ (incf depth) (incf i))
                 (#\] (decf depth)
                  (when (zerop depth) (return-from md-find-bracket i))
                  (incf i))
                 (t (incf i)))))
    nil))

(defun md-punctuation-p (char)
  (find char "\\`*_{}[]()#+-.!|<>~\""))

(defparameter *md-html-tags*
  '("a" "b" "br" "code" "details" "div" "em" "hr" "i" "img" "kbd" "li" "ol" "p" "pre"
    "span" "strong" "sub" "summary" "sup" "table" "td" "th" "tr" "ul")
  "The names of the HTML elements a document may not use.  Another <word>
is text (the generated model reference writes <parent-id>).")

(defun md-html-start-p (string i)
  "True when the < at I in STRING starts raw HTML (a comment, an end tag,
a tag of *MD-HTML-TAGS*) or an autolink."
  (let* ((next (and (< (1+ i) (length string)) (char string (1+ i))))
         (end (position-if-not (lambda (char) (or (alphanumericp char) (char= char #\-)))
                               string :start (min (1+ i) (length string)))))
    (and next
         (or (find next "/!")
             (and (alpha-char-p next)
                  (or (member (subseq string (1+ i) end) *md-html-tags* :test #'string-equal)
                      (and end (find (char string end) ":@"))))))))

(defun md-parse-inlines (string)
  "STRING as a list of inlines."
  (let ((items '()) (text (make-string-output-stream)) (i 0) (length (length string)))
    (labels ((flush ()
               (let ((s (get-output-stream-string text)))
                 (when (plusp (length s)) (push s items))))
             (add (item) (flush) (push item items))
             (word-start-p ()
               (or (zerop i) (not (alphanumericp (char string (1- i)))))))
      (loop while (< i length)
            do (let ((char (char string i)))
                 (cond
                   ((and (char= char #\\) (< (1+ i) length) (md-punctuation-p (char string (1+ i))))
                    (write-char (char string (1+ i)) text) (incf i 2))
                   ((and (char= char #\\) (= (1+ i) length)) (add '(:break)) (incf i))
                   ((char= char #\Newline)
                    (let ((trailing (get-output-stream-string text)))
                      (cond ((and (>= (length trailing) 2)
                                  (string= "  " trailing :start2 (- (length trailing) 2)))
                             (write-string (string-right-trim " " trailing) text)
                             (add '(:break)))
                            (t (write-string (string-right-trim " " trailing) text)
                               (write-char #\Newline text))))
                    (incf i))
                   ((char= char #\`)
                    (let* ((run (- (or (position #\` string :start i :test-not #'char=) length) i))
                           (end (md-skip-code string i)))
                      (cond ((null end)
                             ;; As in CommonMark, backticks without a partner are text.
                             (write-string string text :start i :end (+ i run))
                             (incf i run))
                            (t
                             (let ((body (substitute #\Space #\Newline
                                                     (subseq string (+ i run) (- end run)))))
                               (when (and (> (length body) 1) (char= (char body 0) #\Space)
                                          (char= (char body (1- (length body))) #\Space)
                                          (find #\Space body :test-not #'char=))
                                 (setf body (subseq body 1 (1- (length body)))))
                               (add (list :code body))
                               (setf i end))))))
                   ((and (member char '(#\* #\_)) (uiop:string-prefix-p (make-string 2 :initial-element char) (subseq string i))
                         (< (+ i 2) length) (char/= (char string (+ i 2)) #\Space)
                         (or (char= char #\*) (word-start-p))
                         (md-find-closer string (+ i 2) (make-string 2 :initial-element char)))
                    (let ((end (md-find-closer string (+ i 2) (make-string 2 :initial-element char))))
                      (add (list :strong (md-parse-inlines (subseq string (+ i 2) end))))
                      (setf i (+ end 2))))
                   ((and (member char '(#\* #\_))
                         (< (1+ i) length) (not (member (char string (1+ i)) '(#\Space #\Newline)))
                         (or (char= char #\*) (word-start-p))
                         (md-find-closer string (1+ i) (string char)))
                    (let ((end (md-find-closer string (1+ i) (string char))))
                      (add (list :em (md-parse-inlines (subseq string (1+ i) end))))
                      (setf i (1+ end))))
                   ((and (char= char #\!) (< (1+ i) length) (char= (char string (1+ i)) #\[))
                    (markdown-fail "unsupported: image"))
                   ((char= char #\[)
                    (let* ((close (md-find-bracket string i))
                           (paren (and close (< (1+ close) length) (char= (char string (1+ close)) #\())))
                      (cond (paren
                             (let ((end (position #\) string :start close)))
                               (unless end (markdown-fail "unterminated link"))
                               (let ((href (subseq string (+ close 2) end)))
                                 (when (or (zerop (length href)) (find #\Space href))
                                   (markdown-fail "unsupported: link destination ~S" href))
                                 (add (list :link (md-parse-inlines (subseq string (1+ i) close)) href))
                                 (setf i (1+ end)))))
                            ((and close (< (1+ close) length) (char= (char string (1+ close)) #\[))
                             (markdown-fail "unsupported: reference link"))
                            (t (write-char char text) (incf i)))))
                   ((and (char= char #\<) (md-html-start-p string i))
                    (markdown-fail "unsupported: raw HTML or autolink"))
                   (t (write-char char text) (incf i)))))
      (flush)
      (nreverse items))))

;;; Blocks

(defun md-table-cells (text)
  "The cells of the table row TEXT, trimmed; a | inside a code span
does not split."
  (let ((cells '()) (cell (make-string-output-stream)) (i 0)
        (text (string-trim " " text)))
    (when (uiop:string-prefix-p "|" text) (incf i))
    (loop while (< i (length text))
          do (let ((char (char text i)))
               (cond ((char= char #\`)
                      (let ((end (or (md-skip-code text i) (1+ i))))
                        (write-string text cell :start i :end end)
                        (setf i end)))
                     ((and (char= char #\\) (< (1+ i) (length text)) (char= (char text (1+ i)) #\|))
                      (write-char #\| cell) (incf i 2))
                     ((char= char #\|)
                      (push (string-trim " " (get-output-stream-string cell)) cells)
                      (incf i))
                     (t (write-char char cell) (incf i)))))
    (let ((last (string-trim " " (get-output-stream-string cell))))
      (when (plusp (length last)) (push last cells)))
    (nreverse cells)))

(defun md-separator-aligns (text)
  "The alignments (:left :right :center or NIL) of the table separator
row TEXT, or :NONE when TEXT is not one."
  (let ((cells (md-table-cells text)))
    (if (and cells
             (every (lambda (cell)
                      (and (find #\- cell)
                           (every (lambda (char) (find char "-:")) cell)))
                    cells))
        (mapcar (lambda (cell)
                  (let ((left (char= (char cell 0) #\:))
                        (right (char= (char cell (1- (length cell))) #\:)))
                    (cond ((and left right) :center) (right :right) (left :left))))
                cells)
        :none)))

(defun md-strip (lines indent)
  "LINES with INDENT leading spaces removed from each non-blank line."
  (mapcar (lambda (line)
            (if (md-blank-p line)
                (md-line (md-line-number line) "")
                (md-line (md-line-number line) (subseq (md-line-text line) indent))))
          lines))

(defun md-parse-list (lines)
  "Read the list at the head of LINES: (values BLOCK REMAINING-LINES)."
  (multiple-value-bind (base-indent ordered start) (md-list-marker (md-line-text (first lines)))
    (let ((items '()) (tight t) (rest lines))
      (loop
        (let ((head (first rest)))
          (multiple-value-bind (indent item-ordered number content text)
              (and rest (md-list-marker (md-line-text head)))
            (declare (ignore number))
            (unless (and rest indent (= indent base-indent) (eq (and item-ordered t) (and ordered t)))
              (return))
            (let ((body (list (md-line (md-line-number head) text)))
                  (remaining (rest rest)) (pending '()))
              (loop
                (let ((line (first remaining)))
                  (cond ((null line) (return))
                        ((md-blank-p line) (push line pending) (pop remaining))
                        ((>= (md-indent (md-line-text line)) content)
                         (dolist (blank (reverse pending))
                           (push (md-line (md-line-number blank) "") body))
                         (when pending (setf tight nil))
                         (setf pending '())
                         (push (first (md-strip (list line) content)) body)
                         (pop remaining))
                        ((and (null pending)
                              (not (md-block-start-p (md-line-text line))))
                         ;; A lazy continuation of the item's paragraph.
                         (push (md-line (md-line-number line) (string-left-trim " " (md-line-text line)))
                               body)
                         (pop remaining))
                        (t (return)))))
              (when pending
                (let ((next (first remaining)))
                  (if (and next (md-list-marker (md-line-text next))
                           (= (md-indent (md-line-text next)) base-indent))
                      (setf tight nil)
                      (setf remaining (append (reverse pending) remaining)))))
              (let ((blocks (md-parse-blocks (nreverse body))))
                (push blocks items))
              (setf rest remaining)))))
      (values (list :list (and ordered t) (and ordered start) tight (nreverse items))
              rest))))

(defun md-parse-blocks (lines)
  "LINES (MD-LINEs) as a list of blocks, headings without ids."
  (let ((blocks '()))
    (loop while lines
          do (let* ((line (pop lines)) (text (md-line-text line))
                    (*markdown-line* (md-line-number line)))
               (cond
                 ((md-blank-p line))
                 ((uiop:string-prefix-p "<!--" text)
                  (loop until (or (search "-->" (md-line-text line))
                                  (null lines))
                        do (setf line (pop lines)))
                  (unless (search "-->" (md-line-text line))
                    (markdown-fail "unterminated comment")))
                 ((md-fence-info text)
                  (let ((info (md-fence-info text)) (body '()))
                    (loop
                      (when (null lines) (markdown-fail "unterminated fenced block"))
                      (let ((next (pop lines)))
                        (when (string= "```" (string-right-trim " " (md-line-text next)))
                          (return))
                        (push (md-line-text next) body)))
                    (push (list :code info (format nil "~{~A~^~%~}" (nreverse body))) blocks)))
                 ((md-heading-parts text)
                  (multiple-value-bind (level title) (md-heading-parts text)
                    (push (list :heading level (md-parse-inlines title) nil) blocks)))
                 ((uiop:string-prefix-p ">" text)
                  (let ((quoted (list line)))
                    (loop while (and lines (uiop:string-prefix-p ">" (md-line-text (first lines))))
                          do (push (pop lines) quoted))
                    (push (list :quote
                                (md-parse-blocks
                                 (mapcar (lambda (l)
                                           (let ((s (md-line-text l)))
                                             (md-line (md-line-number l)
                                                      (subseq s (if (uiop:string-prefix-p "> " s) 2 1)))))
                                         (nreverse quoted))))
                          blocks)))
                 ((and (md-table-row-p text) lines
                       (listp (md-separator-aligns (md-line-text (first lines)))))
                  (let* ((aligns (md-separator-aligns (md-line-text (pop lines))))
                         (header (mapcar #'md-parse-inlines (md-table-cells text)))
                         (rows '()))
                    (unless (= (length aligns) (length header))
                      (markdown-fail "table header and separator differ in width"))
                    (loop while (and lines (md-table-row-p (md-line-text (first lines))))
                          do (let* ((row (pop lines))
                                    (*markdown-line* (md-line-number row))
                                    (cells (md-table-cells (md-line-text row))))
                               (unless (= (length cells) (length header))
                                 (markdown-fail "table row of ~D cells under a header of ~D"
                                                (length cells) (length header)))
                               (push (mapcar #'md-parse-inlines cells) rows)))
                    (push (list :table aligns header (nreverse rows)) blocks)))
                 ((md-table-row-p text)
                  (markdown-fail "unsupported: a table row without a header separator"))
                 ((md-list-marker text)
                  (multiple-value-bind (block rest) (md-parse-list (cons line lines))
                    (push block blocks)
                    (setf lines rest)))
                 (t
                  (md-check-line text t)
                  (when (and (uiop:string-prefix-p "[" text) (search "]:" text))
                    (markdown-fail "unsupported: link reference definition"))
                  (let ((paragraph (list (string-left-trim " " text))))
                    (loop while (and lines (not (md-blank-p (first lines)))
                                     (not (md-block-start-p (md-line-text (first lines)))))
                          do (let ((next (pop lines)))
                               (let ((*markdown-line* (md-line-number next)))
                                 (md-check-line (md-line-text next) nil))
                               (push (string-left-trim " " (md-line-text next)) paragraph)))
                    (push (list :paragraph
                                (md-parse-inlines (format nil "~{~A~^~%~}" (nreverse paragraph))))
                          blocks))))))
    (nreverse blocks)))

;;; Documents

(defstruct (markdown-document (:constructor make-markdown-document (blocks headings)))
  "A read file: its BLOCKS and its HEADINGS, (LEVEL ID TEXT) in order,
each id unique in the document."
  (blocks '() :read-only t)
  (headings '() :read-only t))

(defun markdown-inline-text (inlines)
  "The plain text of INLINES."
  (with-output-to-string (out)
    (labels ((walk (items)
               (dolist (item items)
                 (etypecase item
                   (string (write-string item out))
                   (cons (ecase (first item)
                           (:code (write-string (second item) out))
                           ((:strong :em :link) (walk (second item)))
                           (:break (write-char #\Space out))))))))
      (walk inlines))))

(defun md-give-ids (blocks)
  "BLOCKS with a unique id on each heading, and the headings found
inside lists and quotes left alone (they are not headings of the page);
the second value is the list of (LEVEL ID TEXT)."
  (let ((used (make-hash-table :test 'equal)) (headings '()))
    (values
     (mapcar (lambda (block)
               (if (eq (first block) :heading)
                   (destructuring-bind (level inlines id) (rest block)
                     (declare (ignore id))
                     (let* ((text (markdown-inline-text inlines))
                            (slug (md-slug text))
                            (count (incf (gethash slug used 0)))
                            (id (if (= count 1) slug (format nil "~A-~D" slug count))))
                       (push (list level id text) headings)
                       (list :heading level inlines id)))
                   block))
             blocks)
     (nreverse headings))))

(defun read-markdown (string &key (file "markdown"))
  "The MARKDOWN-DOCUMENT of STRING, a Markdown text of the supported
subset (the file FILE for the errors); signal a MARKDOWN-ERROR for a
construct outside it."
  (let* ((*markdown-file* file) (*markdown-line* 1)
         (blocks (md-parse-blocks (md-split-lines string))))
    (multiple-value-bind (blocks headings) (md-give-ids blocks)
      (make-markdown-document blocks headings))))

(defun read-markdown-file (pathname &key (file (file-namestring pathname)))
  "The MARKDOWN-DOCUMENT of the UTF-8 file PATHNAME."
  (read-markdown (uiop:read-file-string pathname :external-format :utf-8) :file file))

(defun markdown-code-blocks (document)
  "The fenced blocks of DOCUMENT, in order, each (INFO TEXT), those in
lists and quotes included."
  (let ((found '()))
    (labels ((walk (blocks)
               (dolist (block blocks)
                 (case (first block)
                   (:code (push (list (second block) (third block)) found))
                   (:list (mapc #'walk (fifth block)))
                   (:quote (walk (second block)))))))
      (walk (markdown-document-blocks document)))
    (nreverse found)))

;;; Rendering

(defun markdown-plain-code (emitter text info)
  "The default MARKDOWN-CODE-RENDERER: TEXT as escaped text."
  (declare (ignore info))
  (emit-text emitter text))

(defun markdown-highlighted-code (emitter text info)
  "The default MARKDOWN-CODE-RENDERER: Lisp blocks (INFO \"lisp\") through
the site's highlighter, any other language as escaped text."
  (if (string= info "lisp")
      (highlight-lisp-string text emitter)
      (markdown-plain-code emitter text info)))

(defvar *markdown-code-renderer* 'markdown-highlighted-code
  "The function of (EMITTER TEXT INFO) that writes the text of a fenced
block inside its code element, INFO being the language (\"lisp\", \"sh\",
…).")

(defvar *markdown-link-resolver* #'identity
  "The function that maps the href of a link of the source to the one
written.")

(defparameter *markdown-repl-prompt* "CL-USER> "
  "The prompt that starts an input line of a lisp-repl block.")

(defun markdown-emit-code (emitter info text)
  "Write the fenced block TEXT of language INFO (the first word of the
info string) as pre.code-block."
  (let* ((language (subseq info 0 (position #\Space info)))
         (renderer *markdown-code-renderer*))
    (with-element (emitter :pre :class "code-block")
      (with-element (emitter :code :class (and (plusp (length language))
                                               (format nil "language-~A" language)))
        (if (string= language "lisp-repl")
            ;; IN-INPUT: the previous line was input, so an indented line
            ;; goes on with its form; output or a blank line ends it.
            (let ((in-input nil))
              (loop for (line . more) on (uiop:split-string text :separator '(#\Newline))
                    do (cond ((uiop:string-prefix-p *markdown-repl-prompt* line)
                              (setf in-input t)
                              (emit-element emitter :span '(:class "repl-prompt")
                                            (string-right-trim " " *markdown-repl-prompt*))
                              (emit-text emitter " ")
                              (funcall renderer emitter
                                       (subseq line (length *markdown-repl-prompt*)) "lisp"))
                             ((and in-input (plusp (length line)) (char= (char line 0) #\Space))
                              (funcall renderer emitter line "lisp"))
                             (t (setf in-input nil)
                                (if (plusp (length line))
                                    (emit-element emitter :span '(:class "tok-result") line)
                                    (emit-text emitter line))))
                       (when more (emit-text emitter (string #\Newline)))))
            (funcall renderer emitter text language))))))

(defun markdown-emit-inlines (emitter inlines)
  "Write INLINES."
  (dolist (item inlines)
    (if (stringp item)
        (emit-text emitter item)
        (ecase (first item)
          (:code (emit-element emitter :code '() (second item)))
          (:strong (with-element (emitter :strong) (markdown-emit-inlines emitter (second item))))
          (:em (with-element (emitter :em) (markdown-emit-inlines emitter (second item))))
          (:break (emit-void emitter :br))
          (:link (with-element (emitter :a :href (funcall *markdown-link-resolver* (third item)))
                   (markdown-emit-inlines emitter (second item))))))))

(defun markdown-emit-blocks (emitter blocks &key tight)
  "Write BLOCKS; with TIGHT a paragraph is written without its p."
  (dolist (block blocks)
    (ecase (first block)
      (:heading (destructuring-bind (level inlines id) (rest block)
                  (let ((tag (intern (format nil "H~D" level) :keyword)))
                    (with-element (emitter tag :id id)
                      (markdown-emit-inlines emitter inlines)))))
      (:paragraph (if tight
                      (markdown-emit-inlines emitter (second block))
                      (with-element (emitter :p) (markdown-emit-inlines emitter (second block)))))
      (:code (markdown-emit-code emitter (second block) (third block)))
      (:quote (with-element (emitter :blockquote) (markdown-emit-blocks emitter (second block))))
      (:list (destructuring-bind (ordered start tight items) (rest block)
               (with-element (emitter (if ordered :ol :ul) :start (and start (/= start 1) start))
                 (dolist (item items)
                   (with-element (emitter :li) (markdown-emit-blocks emitter item :tight tight))))))
      (:table (destructuring-bind (aligns header rows) (rest block)
                (flet ((row (cells tag)
                         (with-element (emitter :tr)
                           (loop for cell in cells for align in aligns
                                 do (with-element (emitter tag :class (and align
                                                                           (format nil "align-~(~A~)" align)))
                                      (markdown-emit-inlines emitter cell))))))
                  (with-element (emitter :table)
                    (with-element (emitter :thead) (row header :th))
                    (with-element (emitter :tbody)
                      (dolist (cells rows) (row cells :td))))))))))

(defun markdown-emit (emitter document)
  "Write the blocks of DOCUMENT with EMITTER."
  (markdown-emit-blocks emitter (markdown-document-blocks document)))
