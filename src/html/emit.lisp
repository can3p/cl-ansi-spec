;;;; src/html/emit.lisp
;;;;
;;;; The emitter (docs/site.md, "The emitter"): elements are written only
;;;; through its constructors, as HTML5, every text and attribute value
;;;; escaped, so that a page is well formed by construction; a page is
;;;; streamed to its file, never held as a tree.  While it writes, the
;;;; emitter records every id and every internal href, which the link
;;;; check reads (LINK-PROBLEMS): no page is parsed back.

(in-package #:cl-ansi-spec/html)

;;; Elements

(defparameter *void-elements*
  '(:area :base :br :col :embed :hr :img :input :link :meta :source :track :wbr)
  "The HTML elements that have no content and no end tag: EMIT-VOID
writes them, WITH-ELEMENT refuses them.")

(defparameter *emit-raw-text-elements* '(:script :style)
  "Elements whose content is not escaped text: the emitter writes them
empty (a script by its src), never with text.")

(defparameter *emit-phrasing-elements*
  '(:p :span :a :code :em :strong :i :b :sub :sup :var :kbd :samp :cite :abbr
    :dfn :q :small :mark :h1 :h2 :h3 :h4 :h5 :h6 :dt :summary :pre
    :math)
  "Elements whose content is phrasing content: inside one, a block (a
div) is not allowed, so a renderer writes spans (EMITTER-PHRASING-P).")

(defparameter *emit-line-elements*
  '(:html :head :body :header :footer :main :nav :section :article :aside :div
    :p :ul :ol :li :dl :dt :dd :table :thead :tbody :tr :caption :details
    :summary :figure :figcaption :h1 :h2 :h3 :h4 :h5 :h6 :title :meta :link
    :script :pre :blockquote)
  "Elements followed by a newline in the file, for a reader of the
source; never inside a pre, where the newline would be content.")

(defun emit-check-name (name what)
  "The HTML name of NAME, a keyword read in the standard case (:DIV,
:DATA-SRC): a letter, then letters, digits and hyphens, in lower case.
Any other symbol is an error."
  (let ((string (and (keywordp name)
                     (string= (symbol-name name) (string-upcase (symbol-name name)))
                     (string-downcase (symbol-name name)))))
    (unless (and string (plusp (length string))
                 (char<= #\a (char string 0) #\z)
                 (every (lambda (char) (or (char<= #\a char #\z) (char<= #\0 char #\9)
                                           (char= char #\-)))
                        string))
      (error "Not an HTML ~A name: ~S." what name))
    string))

;;; Link records

(defstruct (link-records (:constructor make-link-records ()))
  "What the pages of a site wrote: IDS, a table from each page's path to
the table of the ids written on it (each to the number of times it was
written); FILES, the other files of the site (assets, data) by path; and
HREFS, every internal href written, newest first, each a list (FROM
HREF PAGE FRAGMENT): the page it was written on, the href, and the path
and fragment (or NIL) it resolves to (PAGE NIL when it leaves the
site's root)."
  (ids (make-hash-table :test 'equal) :read-only t)
  (files (make-hash-table :test 'equal) :read-only t)
  (hrefs '()))

(defun record-file (records path)
  "Record PATH (relative to the site's root) as a file of the site that is
not a page: an href to it is then sound."
  (setf (gethash path (link-records-files records)) t)
  path)

(defun recorded-pages (records)
  "The paths of the pages RECORDS holds, sorted."
  (sort (loop for path being the hash-keys of (link-records-ids records) collect path)
        #'string<))

(defun recorded-ids (records path)
  "The ids written on the page at PATH, sorted."
  (let ((ids (gethash path (link-records-ids records))))
    (and ids (sort (loop for id being the hash-keys of ids collect id) #'string<))))

(defstruct (link-problem (:constructor make-link-problem (from href reason)))
  "A violation of the site's link invariants: the page FROM, the HREF (or
id) concerned and the REASON, a string."
  (from "" :type string :read-only t)
  (href "" :type string :read-only t)
  (reason "" :type string :read-only t))

(defun link-problems (records)
  "The violations of the link invariants in RECORDS: first each id
written twice on one page, by page and id, then, in the order they were
written, each internal href whose page is neither a page written nor a
recorded file, or whose fragment is no id of its page (\"#\" alone, the
page's top, is sound)."
  (let ((problems '()) (ids (link-records-ids records)))
    (loop for path being the hash-keys of ids using (hash-value table)
          do (loop for id being the hash-keys of table using (hash-value count)
                   when (> count 1)
                     do (push (make-link-problem path id (format nil "id written ~D times" count))
                              problems)))
    (setf problems (sort problems (lambda (a b)
                                    (or (string< (link-problem-from a) (link-problem-from b))
                                        (and (string= (link-problem-from a) (link-problem-from b))
                                             (string< (link-problem-href a)
                                                      (link-problem-href b)))))))
    (dolist (record (reverse (link-records-hrefs records)) (nreverse problems))
      (destructuring-bind (from href page fragment) record
        (let ((reason
                (cond ((null page) "leaves the site's root")
                      ((gethash page (link-records-files records))
                       (and fragment (string/= fragment "")
                            "a fragment into a file that is not a page"))
                      ((null (gethash page ids)) (format nil "no page ~A" page))
                      ((and fragment (string/= fragment "")
                            (not (gethash fragment (gethash page ids))))
                       (format nil "no id ~A on ~A" fragment page)))))
          (when reason
            (push (make-link-problem from href reason) problems)))))))

;;; Site paths

(defun emit-split (string char)
  "STRING split at each CHAR."
  (loop for start = 0 then (1+ end)
        for end = (position char string :start start)
        collect (subseq string start end)
        while end))

(defun emit-directory (path)
  "The directory segments of the site path PATH (\"a/b.html\" → (\"a\"))."
  (butlast (emit-split path #\/)))

(defun relative-url (from to &optional fragment)
  "The relative URL, from the page at the site path FROM, of the file at
the site path TO, with FRAGMENT (an id) when given: \"#FRAGMENT\" alone
when TO is FROM."
  (if (and fragment (string= from to))
      (format nil "#~A" fragment)
      (let* ((here (emit-directory from))
             (there (emit-split to #\/))
             (common (loop for a in here for b in (butlast there)
                           while (string= a b) count t)))
        (format nil "~{../~*~}~{~A~^/~}~@[#~A~]"
                (nthcdr common here) (nthcdr common there) fragment))))

(defun emit-external-p (href)
  "True when HREF has a scheme (\"https:\", \"mailto:\") or is
protocol-relative: it leaves the site, and no record checks it."
  (or (and (>= (length href) 2) (string= "//" href :end2 2))
      (let ((colon (position #\: href)))
        (and colon (plusp colon)
             (alpha-char-p (char href 0))
             (every (lambda (char) (or (alphanumericp char) (find char "+.-")))
                    (subseq href 0 colon))
             (not (find #\/ href :end colon))))))

(defun resolve-url (from href)
  "The site path and fragment (or NIL) the relative HREF, written on the
page at the site path FROM, leads to; the path is NIL when HREF climbs
above the site's root or is absolute (/x)."
  (let* ((hash (position #\# href))
         (path (subseq href 0 hash))
         (fragment (and hash (subseq href (1+ hash)))))
    (cond
      ((string= path "") (values from fragment))
      ((char= (char path 0) #\/) (values nil fragment))
      (t
        (let ((segments (reverse (emit-directory from))))
          (dolist (segment (emit-split path #\/)
                           (values (format nil "~{~A~^/~}" (reverse segments)) fragment))
            (cond ((or (string= segment ".") (string= segment "")))
                  ((string= segment "..")
                   (if segments
                       (pop segments)
                       (return (values nil fragment))))
                  (t (push segment segments)))))))))

;;; The emitter

(defstruct (emitter (:constructor %make-emitter (stream path records report page site)))
  "What writes one page: the STREAM, a character stream to its file; the
page's PATH relative to the site's root (\"entries/car.html\"); the
link RECORDS every page of the site shares; the site REPORT (a
SITE-REPORT) problems are noted in; the PAGE (a PAGE of the page map)
and the SITE it belongs to, for the layers above.  OPEN is the stack of
the elements open, innermost first."
  (stream nil :read-only t)
  (path "" :type string :read-only t)
  (records nil :read-only t)
  (report nil :read-only t)
  (page nil :read-only t)
  (site nil :read-only t)
  (open '() :type list))

(defun make-emitter (stream path &key (records (make-link-records)) report page site)
  "An emitter writing the page at the site PATH to STREAM, its ids and
hrefs recorded in RECORDS: the page is recorded as written, even when it
writes no id, and the ids of an earlier writing of it are forgotten."
  (setf (gethash path (link-records-ids records)) (make-hash-table :test 'equal))
  (%make-emitter stream path records report page site))

(defun emitter-phrasing-p (emitter)
  "True when an element open in EMITTER holds phrasing content only (a
p, a span, a heading, …): a block may not be written there."
  (some (lambda (tag) (member tag *emit-phrasing-elements*)) (emitter-open emitter)))

(defun emit-text (emitter text)
  "Write TEXT (a string, or any object, written as by PRINC) as escaped
text: & < > become their character references."
  (when (member (first (emitter-open emitter)) *emit-raw-text-elements*)
    (error "No text may be written inside ~(~A~)." (first (emitter-open emitter))))
  (let ((stream (emitter-stream emitter)))
    (loop for char across (if (stringp text) text (princ-to-string text))
          do (case char
               (#\& (write-string "&amp;" stream))
               (#\< (write-string "&lt;" stream))
               (#\> (write-string "&gt;" stream))
               (t (write-char char stream)))))
  (values))

(defun emit-attribute-value (value stream)
  "Write VALUE escaped for a double-quoted attribute: & < > \" become
their character references."
  (loop for char across value
        do (case char
             (#\& (write-string "&amp;" stream))
             (#\< (write-string "&lt;" stream))
             (#\> (write-string "&gt;" stream))
             (#\" (write-string "&quot;" stream))
             (t (write-char char stream)))))

(defun emit-attribute-string (value)
  "The text of the attribute VALUE: a string, an integer, or a list of
strings (a class list, joined by spaces, NILs left out)."
  (etypecase value
    (string value)
    (integer (princ-to-string value))
    (list (format nil "~{~A~^ ~}" (remove nil value)))))

(defun emit-record-id (emitter id)
  "Record that the page of EMITTER wrote the id ID."
  (let ((table (gethash (emitter-path emitter) (link-records-ids (emitter-records emitter)))))
    (incf (gethash id table 0))))

(defun emit-record-href (emitter href)
  "Record HREF, written by the page of EMITTER, when it is internal."
  (unless (emit-external-p href)
    (multiple-value-bind (page fragment) (resolve-url (emitter-path emitter) href)
      (push (list (emitter-path emitter) href page fragment)
            (link-records-hrefs (emitter-records emitter))))))

(defun emit-attributes (emitter attributes)
  "Write ATTRIBUTES, a plist of keyword names and values: NIL leaves the
attribute out, T writes it bare (a boolean attribute), any other value
as EMIT-ATTRIBUTE-STRING gives it.  An inline style is refused: classes
name meaning, the stylesheet decides looks."
  (let ((stream (emitter-stream emitter)))
    (loop for (name value) on attributes by #'cddr
          for string = (emit-check-name name "attribute")
          do (when (eq name :style)
               (error "No inline style: give the element a class."))
             (when value
               (write-char #\Space stream)
               (write-string string stream)
               (unless (eq value t)
                 (let ((text (emit-attribute-string value)))
                   (case name
                     (:id (emit-record-id emitter text))
                     ((:href :src) (emit-record-href emitter text)))
                   (write-string "=\"" stream)
                   (emit-attribute-value text stream)
                   (write-char #\" stream)))))))

(defun emit-newline (emitter tag)
  "End the line after TAG when it is one of *EMIT-LINE-ELEMENTS* and no
pre is open."
  (when (and (member tag *emit-line-elements*)
             (not (member :pre (emitter-open emitter))))
    (terpri (emitter-stream emitter))))

(defun emit-open (emitter tag attributes)
  "Write the start tag of TAG with ATTRIBUTES and push it on the open
elements."
  (let ((name (emit-check-name tag "element")))
    (when (member tag *void-elements*)
      (error "~(~A~) is a void element: EMIT-VOID writes it." tag))
    (format (emitter-stream emitter) "<~A" name)
    (emit-attributes emitter attributes)
    (write-char #\> (emitter-stream emitter))
    (push tag (emitter-open emitter))))

(defun emit-close (emitter tag)
  "Write the end tag of TAG, the innermost open element."
  (unless (eq tag (first (emitter-open emitter)))
    (error "Closing ~(~A~) while ~(~A~) is open." tag (first (emitter-open emitter))))
  (pop (emitter-open emitter))
  (format (emitter-stream emitter) "</~(~A~)>" tag)
  (emit-newline emitter tag))

(defmacro with-element ((emitter tag &rest attributes) &body body)
  "Write the element TAG (a keyword) with ATTRIBUTES (alternating
keywords and forms, evaluated) around what BODY writes with EMITTER."
  (let ((e (gensym "EMITTER")) (tg (gensym "TAG")))
    `(let ((,e ,emitter) (,tg ,tag))
       (emit-open ,e ,tg (list ,@attributes))
       (multiple-value-prog1 (progn ,@body)
         (emit-close ,e ,tg)))))

(defun emit-element (emitter tag attributes &optional text)
  "Write the element TAG with ATTRIBUTES (a plist) holding TEXT, escaped,
when given."
  (emit-open emitter tag attributes)
  (when text
    (emit-text emitter text))
  (emit-close emitter tag))

(defun emit-void (emitter tag &rest attributes)
  "Write the void element TAG (one of *VOID-ELEMENTS*) with ATTRIBUTES."
  (let ((name (emit-check-name tag "element")))
    (unless (member tag *void-elements*)
      (error "~(~A~) is not a void element." tag))
    (format (emitter-stream emitter) "<~A" name)
    (emit-attributes emitter attributes)
    (write-char #\> (emitter-stream emitter))
    (emit-newline emitter tag)))

(defun emit-doctype (emitter)
  "Write the document type declaration that starts every page."
  (unless (null (emitter-open emitter))
    (error "The doctype comes before every element."))
  (format (emitter-stream emitter) "<!doctype html>~%"))
