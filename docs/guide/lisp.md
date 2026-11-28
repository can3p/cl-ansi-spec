# Use it from Common Lisp

Every chapter of the standard is published as one S-expression file that the
standard reader reads. This guide builds a documentation lookup for the
standard's symbols in about thirty lines, with no libraries. Every result
shown is checked by this project's test suite against the current export.

## 1. Get the data

The export lives on this site under `data/export/`, and any checkout of the
repository writes it with `make export` (into `build/export/`):

```sh
git clone https://github.com/can3p/cl-ansi-spec
cd cl-ansi-spec
make export
ls build/export/
```

```text
chapters  glossary.json  glossary.sexp  index.json  index.sexp  manifest.json  report.json
```

Each `chapters/*.sexp` file is a property list with two keys,
`:schema-version` and `:chapter`. A node of the model is a list whose first
element is its kind (a keyword); the rest is a property list. Text is a
plain string.

## 2. What an entry looks like

The entry for `endp`, shortened, from `chapters/ChapFourteen.sexp`:

```lisp excerpt
(:dictionary-entry :id "endp" :names ("endp") :entry-kind :function
 :parts
 ((:part :title "Syntax" :content
   ((:operator-signature :operator :function :names ("endp")
     :lambda-list ("list") :values ("generalized-boolean") …)))
  (:part :title "Arguments and Values" :content
   ((:paragraph :content
     ((:param :name "list") "—a "
      (:term-ref :text "list" :target (:glossary "list")) …
```

## 3. Load every entry by name

```lisp
(defvar *entries* (make-hash-table :test 'equal))

(defun read-export (path)
  (with-open-file (in path :external-format :utf-8)
    (with-standard-io-syntax
      (let ((*read-eval* nil))
        (read in)))))

(defun walk (fn node)
  "Call FN on NODE and on every node below it."
  (when (and (consp node) (keywordp (first node)))
    (funcall fn node)
    (loop for (nil value) on (rest node) by #'cddr
          when (listp value)
            do (mapc (lambda (child) (walk fn child)) value))))

(defun load-spec (directory)
  "Index every dictionary entry under DIRECTORY by each of its names."
  (dolist (file (directory (merge-pathnames "chapters/*.sexp" directory)))
    (walk (lambda (node)
            (when (eq (first node) :dictionary-entry)
              (dolist (name (getf (rest node) :names))
                (setf (gethash name *entries*) (rest node)))))
          (getf (read-export file) :chapter)))
  (hash-table-count *entries*))
```

An entry that documents several operators is stored under each of its names:

```lisp-repl
CL-USER> (load-spec #p"build/export/")
962
CL-USER> (getf (gethash "mapcar" *entries*) :names)
("mapc" "mapcar" "mapcan" "mapl" "maplist" "mapcon")
CL-USER> (getf (gethash "*print-radix*" *entries*) :entry-kind)
:VARIABLE
```

## 4. Look a symbol up

Names are spelled as the standard spells them, in lower case. Each part of an
entry carries the title the standard gives it:

```lisp
(defun find-entry (symbol)
  (gethash (string-downcase (symbol-name symbol)) *entries*))

(defun entry-part-titles (symbol)
  (mapcar (lambda (part) (getf (rest part) :title))
          (getf (find-entry symbol) :parts)))

(defun entry-signature (symbol)
  (let* ((syntax (first (getf (find-entry symbol) :parts)))
         (signature (rest (first (getf (rest syntax) :content)))))
    (list (getf signature :lambda-list) '-> (getf signature :values))))
```

```lisp-repl
CL-USER> (getf (find-entry 'endp) :entry-kind)
:FUNCTION
CL-USER> (entry-signature 'endp)
(("list") -> ("generalized-boolean"))
CL-USER> (entry-part-titles 'endp)
("Syntax" "Arguments and Values" "Description" "Examples" "Side Effects"
 "Affected By" "Exceptional Situations" "See Also" "Notes")
```

## Where to take it

- **Editor help.** Answer an editor's "describe this symbol" request from
  `*entries*`, offline. To open the page instead, any page of this site
  accepts `?q=<name>` and jumps to that symbol's entry.
- **Follow references.** A `:term-ref`'s `:target` is a kind and an id:
  `(:glossary "list")`. Index `glossary.sexp` the same way to resolve it.
- **Check code against the standard.** Lambda lists and entry kinds are data.

The node kinds and their fields are listed in the model reference; the JSON
export holds the same tree.
