;;;; src/html/texts.lisp
;;;;
;;;; The site's own words (docs/site.md, "Labels and texts"): every word a
;;;; page shows comes from the model or from here.  The navigation
;;;; labels, the label of each entry kind as the sources write it (the
;;;; \ftype text), the facts of spec/PROVENANCE.md that sources.html
;;;; states, and the text of about.html.

(in-package #:cl-ansi-spec/html)

(defparameter *site-title* "ANSI Common Lisp draft standard (dpANS3)"
  "The site's name: the title of its first page and of every page's
header.")

(defparameter *site-name* "cl-ansi-spec"
  "The short name of the site beside the logo mark in the header.")

(defparameter *navigation-labels*
  '((:standard . "Standard")
    (:contents . "Contents")
    (:glossary . "Glossary")
    (:index . "Index")
    (:sources . "Sources")
    (:defects . "Defects")
    (:about . "About")
    (:guides . "Guides")
    (:data . "Data")
    (:reference . "Reference")
    (:github . "GitHub")
    (:index-other . "Other")
    (:revision . "Revision")
    (:commit . "commit")
    (:unknown . "unknown")
    (:none . "None.")
    (:site . "Site")
    (:search . "Search symbols…")
    (:search-key . "⌘K")
    (:toggle-theme . "Toggle dark mode")
    (:skip . "Skip to the content")
    (:breadcrumb . "Breadcrumb")
    (:chapter-menu . "In this chapter")
    (:on-this-page . "On this page")
    (:this-entry . "This entry")
    (:source . "Source")
    (:previous . "Previous")
    (:next . "Next")
    (:chapters . "Chapters")
    (:issue . "issue")
    (:issue-starts . "The text marked as issue ~A starts here")
    (:issue-ends . "The text marked as issue ~A ends here"))
  "The site's short labels, by key: the header's navigation (a page's
entry is a key of *PAGE-NAVIGATION*), the shell's controls and landmarks,
the footer's words, the words of the previous/next cards and the issue
marks; :NONE is the sources' word for a part they leave empty.")

(defparameter *home-text*
  '(:headline "The Common Lisp standard, readable and machine-readable."
    :lede "The draft ANSI Common Lisp standard (dpANS3), parsed from its original TeX sources into a semantic model: every chapter, dictionary entry and glossary term. Read it here, or load the same model into your own tools as JSON or S-expressions."
    :read "Read the standard"
    :data "Use the data"
    :model "What the model holds"
    :chapters "Chapters"
    :chapters-note "Every chapter of the draft, numbered as the sources number it."
    :contents "Contents")
  "The words of the home page, by key: the hero's headline and lede, its
two buttons and the headings of the chapters and the contents.")

(defparameter *home-counts*
  '((:section . "Sections")
    (:dictionary-entry . "Dictionary entries")
    (:glossary-entry . "Glossary entries")
    (:index-entry . "Index entries"))
  "The node kinds the hero's card counts in the model, each with its label.")

(defun home-text (key)
  "The text KEY of *HOME-TEXT*."
  (or (getf *home-text* key)
      (site-fail "No home text ~S." key)))

(defun navigation-label (key)
  "The label of KEY in *NAVIGATION-LABELS*."
  (or (cdr (assoc key *navigation-labels*))
      (site-fail "No label for ~S." key)))

(defparameter *entry-kind-labels*
  '((:function . "Function")
    (:system-class . "System Class")
    (:macro . "Macro")
    (:condition-type . "Condition Type")
    (:variable . "Variable")
    (:type . "Type")
    (:accessor . "Accessor")
    (:standard-generic-function . "Standard Generic Function")
    (:special-operator . "Special Operator")
    (:type-specifier . "Type Specifier")
    (:constant-variable . "Constant Variable")
    (:declaration . "Declaration")
    (:restart . "Restart")
    (:local-macro . "Local Macro")
    (:class . "Class")
    (:symbol . "Symbol")
    (:local-function . "Local Function"))
  "The label of each value of the enum ENTRY-KIND: the text of the
\\ftype the sources give it (`make vocab NAME=\\ftype').")

(defun entry-kind-label (kind)
  "The label of the entry kind KIND, as the sources write it."
  (or (cdr (assoc kind *entry-kind-labels*))
      (site-fail "No label for the entry kind ~S." kind)))

(defparameter *project-repository* "https://github.com/can3p/cl-ansi-spec"
  "This repository, which builds the site: sources.html links its
spec/tex/ at the build's commit.")

(defparameter *provenance*
  '(:repository "https://github.com/LispLang/ansi-spec"
    :directory "tex/"
    :commit "e18e52daf7dc5618527a68b7323b8ed7fb1c781a"
    :date "2019-05-21"
    :archive "CMU AI Repository"
    :archive-path "lang/lisp/doc/standard/ansi/dpans/dpans3.tgz"
    :notice "The draft text was released by X3J13 for free distribution"
    :repository-licence "the LispLang repository's own code is MIT-licensed
(Copyright (c) 2014-2019 Fernando Borretti)")
  "Where the sources come from, as spec/PROVENANCE.md states it (a test
checks each fact is still there): the upstream REPOSITORY, its
DIRECTORY and COMMIT (of DATE), the ARCHIVE and ARCHIVE-PATH it took
them from, the sources' NOTICE and the REPOSITORY-LICENCE of its own
code.")

(defun provenance-fact (key)
  "The fact KEY of *PROVENANCE*."
  (or (getf *provenance* key)
      (site-fail "No provenance fact ~S." key)))

(defparameter *about-text*
  '(("This site presents the text of the " (:strong "ANSI Common Lisp draft standard")
     " (dpANS3, prepared by X3J13), read from its TeX sources.")
    ("Every page is generated. The sources are run as TeX would run them, "
     "the meaning their macros mark (a term, a parameter, a dictionary entry, "
     "a reference) is collected into a document model, and the pages are "
     "written from that model alone. No page is written by hand, and nothing "
     "is taken from any other rendering of the standard.")
    ("The text is published as it stands, with its defects: a reference that "
     "does not resolve, a construct no renderer handles yet, an error in the "
     "sources is shown where it occurs and listed on the " (:page :defects "defects page")
     ". Corrections to the sources are made as patches; the "
     (:page :sources "sources page") " says where the sources come from and "
     "lists every patch applied.")
    ("The model is published beside the site as data: "
     (:file "data/export/manifest.json" "the whole export")
     " (JSON and S-expressions, with the problems of the build), "
     (:file "data/sample/manifest.json" "a sample of it") ", and "
     (:file "data/schema/model.schema.json" "its JSON Schema") ".")
    ("This site was built by " (:repository "cl-ansi-spec") " from revision "
     (:revision) " of the draft, at commit " (:commit) "."))
  "The text of about.html, a list of paragraphs, each a list of strings
and of (:STRONG text), (:PAGE page-kind text) (a link to the page of
that kind), (:FILE path text) (a link to a file of the site), (:URL url
text), (:REPOSITORY text) (a link to *PROJECT-REPOSITORY*), and
(:REVISION) and (:COMMIT), the draft's revision and the build's commit,
which the site gives.")
