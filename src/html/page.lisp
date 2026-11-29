;;;; src/html/page.lisp
;;;;
;;;; The site and the page shell (docs/site.md, "The page shell"): what
;;;; one build of the site shares (the model, both reports, the page map,
;;;; the link records), the title of each page, and the shell every page
;;;; goes through: the head with the stylesheet and the script, the
;;;; header's navigation, the page kind's content, the footer with the
;;;; draft's revision and the build's commit.  Also the page kind of
;;;; about.html, whose text is the site's own (texts.lisp).

(in-package #:cl-ansi-spec/html)

(defstruct (site (:constructor make-site
                     (document &key build-report commit
                                    (page-map (build-page-map document))
                                    (site-report (make-site-report))
                                    (records (make-link-records)))))
  "One build of the site: the DOCUMENT (the model's :DOCUMENT node), the
model's BUILD-REPORT, the COMMIT the site is built from (a string, or
NIL when unknown), the PAGE-MAP of the document, the SITE-REPORT the
pages note their problems in, and the link RECORDS every page shares.
DATA-FILES is what WRITE-SITE wrote under data/, for data.html (NIL when
it wrote none)."
  (document nil :read-only t)
  (build-report nil :read-only t)
  (commit nil :read-only t)
  (page-map nil :read-only t)
  (site-report nil :read-only t)
  (records nil :read-only t)
  (data-files nil))

(defparameter *page-assets*
  '("assets/site.css" "assets/theme.js" "assets/filter.js" "assets/sidebar.js"
    "assets/search.js")
  "The site paths of the stylesheet and the scripts every page links,
copied from src/html/assets/ in this order: the stylesheet first, then
the scripts, each deferred unless it is one of *PAGE-BLOCKING-SCRIPTS*.
A new script of the site is added here.")

(defparameter *page-blocking-scripts* '("assets/theme.js")
  "The scripts of *PAGE-ASSETS* the head loads without defer: the theme
is set before the first paint, so that a stored choice does not flash.")

(defparameter *site-font-directory* "vendor/fonts/"
  "The system's directory of the vendored fonts; write-site copies them
to assets/fonts/ (vendor/PROVENANCE.md).")

;;; Titles

(defun page-title (page)
  "The title of PAGE, from the model or the site's own labels."
  (let ((node (page-node page)))
    (flet ((numbered ()
             (format nil "~@[~A ~]~A" (node-field-value node :number)
                     (plain-text (node-field-value node :title)))))
      (ecase (page-kind page)
        (:document *site-title*)
        ((:chapter :section) (numbered))
        (:dictionary-entry (format nil "~{~A~^, ~}" (node-field-value node :names)))
        (:glossary-group (format nil "~A: ~A" (navigation-label :glossary)
                                 (node-field-value node :letter)))
        (:glossary-index (navigation-label :glossary))
        (:index-index (navigation-label :index))
        (:index-group (format nil "~A: ~A" (navigation-label :index)
                              (or (page-label page) (navigation-label :index-other))))
        (:about (navigation-label :about))
        (:guide (getf (guide-entry (page-label page)) :title))
        (:data (navigation-label :data))
        (:sources (navigation-label :sources))
        (:defects (navigation-label :defects))))))

;;; The shell

(defparameter *page-navigation*
  '((:standard :document :document :chapter :section :dictionary-entry)
    (:glossary :glossary-index :glossary-index :glossary-group)
    (:index :index-index :index-index :index-group)
    (:guides :guide :guide)
    (:data :data))
  "The header's navigation, in order: each entry is the label's key, the
kind of the page it links, then the kinds of the pages that belong to it
(the link is marked as the current section on those pages, as the
current page on the page it links).  A new section of the site is one
more entry, and a label in *NAVIGATION-LABELS*.")

(defparameter *page-layouts*
  '((:document . :home)
    (:chapter . :doc) (:section . :doc) (:dictionary-entry . :doc)
    (:guide . :doc))
  "The layout of each page kind, a class of the body, \"layout-home\",
\"layout-doc\" (a chapter sidebar, the page, a rail: WITH-DOC-LAYOUT,
which the page kind's writer calls) or, for a kind not listed,
\"layout-text\" (one column of text).")

(defun page-layout (page)
  "The layout keyword of PAGE: :HOME, :DOC or :TEXT."
  (or (cdr (assoc (page-kind page) *page-layouts*)) :text))

(defun page-url (emitter path)
  "The relative URL of the site PATH from EMITTER's page."
  (relative-url (emitter-path emitter) path))

(defparameter *page-icons*
  '((:search (:circle :cx "11" :cy "11" :r "7") (:path :d "m20 20-3.5-3.5"))
    (:moon (:path :d "M21 12.8A9 9 0 1 1 11.2 3a7 7 0 0 0 9.8 9.8z")))
  "The icons of the shell as SVG shapes: each (SHAPE . ATTRIBUTES), drawn
as outlines on a 24 by 24 box by PAGE-ICON.")

(defun page-icon (emitter name)
  "Write the icon NAME of *PAGE-ICONS* as an inline SVG, hidden from
assistive technology."
  (with-element (emitter :svg :class "icon" :width "16" :height "16" :viewbox "0 0 24 24"
                              :aria-hidden "true")
    (dolist (shape (cdr (assoc name *page-icons*)))
      (destructuring-bind (tag &rest attributes) shape
        (emit-open emitter tag attributes)
        (emit-close emitter tag)))))

(defun page-nav-state (page target members)
  "\"page\" when PAGE is TARGET, the page a navigation link points to,
\"true\" when PAGE is of one of the MEMBERS kinds, else NIL: the value of
aria-current.  Of several pages of one kind only the target is the
current page."
  (cond ((eq page target) "page")
        ((member (page-kind page) members) "true")))

(defun page-header (emitter page)
  "Write the header of PAGE: the logo and name, the navigation, the
search link and the theme button."
  (let* ((map (page-map page))
         (home (find-page map :document))
         (index (find-page map :index-index)))
    (with-element (emitter :header :class "site-header")
      (with-element (emitter :div :class "site-header-inner")
        (with-element (emitter :a :class "site-title" :href (href-to home page))
          (emit-element emitter :span '(:class "logo-mark" :aria-hidden "true") "( )")
          (emit-element emitter :span '(:class "site-name") *site-name*))
        (with-element (emitter :nav :class "site-nav" :aria-label (navigation-label :site))
          (with-element (emitter :ul)
            (loop for (key kind . members) in *page-navigation*
                  for target = (find-page map kind)
                  do (with-element (emitter :li)
                       (emit-element emitter :a
                                     (list :href (href-to target page)
                                           :aria-current (page-nav-state page target members))
                                     (navigation-label key))))))
        (with-element (emitter :a :class "search-open" :href (href-to index page))
          (page-icon emitter :search)
          (emit-element emitter :span '(:class "search-label") (navigation-label :search))
          (emit-element emitter :kbd '() (navigation-label :search-key)))
        ;; The theme button works through the script only: hidden until it runs.
        (with-element (emitter :button :class "theme-toggle" :type "button" :hidden t
                                       :aria-label (navigation-label :toggle-theme))
          (page-icon emitter :moon))))))

(defun page-commit-url (commit)
  "The URL of COMMIT in this repository."
  (format nil "~A/commit/~A" *project-repository* commit))

(defun page-footer (emitter page site)
  "Write the footer of PAGE: the links to the defects, the sources, about
and the repository, the draft's revision and the build's commit."
  (let ((map (page-map page)))
    (with-element (emitter :footer :class "site-footer")
      (with-element (emitter :div :class "site-footer-inner")
        (with-element (emitter :p :class "footer-links")
          (loop for (key . kind) in '((:defects . :defects) (:sources . :sources) (:about . :about))
                do (emit-element emitter :a (list :href (href-to (find-page map kind) page))
                                 (navigation-label key))
                   (emit-text emitter " "))
          (emit-element emitter :a (list :href *project-repository*) (navigation-label :github)))
        (with-element (emitter :p :class "footer-build")
          (emit-text emitter (format nil "~A ~A · " (navigation-label :revision)
                                     (node-field-value (site-document site) :version)))
          (let ((commit (site-commit site)))
            (emit-text emitter (format nil "~A " (navigation-label :commit)))
            (if commit
                (emit-element emitter :a (list :href (page-commit-url commit) :class "commit")
                              (subseq commit 0 (min 12 (length commit))))
                (emit-element emitter :span '(:class "commit") (navigation-label :unknown)))))))))

(defmacro with-page-shell ((emitter page site) &body body)
  "Write the page PAGE of SITE with EMITTER: the doctype, the head, the
header, then what BODY writes inside main, then the footer."
  (let ((e (gensym "EMITTER")) (p (gensym "PAGE")) (s (gensym "SITE")))
    `(let ((,e ,emitter) (,p ,page) (,s ,site))
       (emit-doctype ,e)
       (with-element (,e :html :lang "en")
         (with-element (,e :head)
           (emit-void ,e :meta :charset "utf-8")
           (emit-void ,e :meta :name "viewport" :content "width=device-width, initial-scale=1")
           (emit-element ,e :title '()
                         (if (eq (page-kind ,p) :document)
                             *site-title*
                             (format nil "~A — ~A" (page-title ,p) *site-title*)))
           (dolist (path *page-assets*)
             (cond ((equal (pathname-type path) "css")
                    (emit-void ,e :link :rel "stylesheet" :href (page-url ,e path)))
                   ((member path *page-blocking-scripts* :test #'string=)
                    (with-element (,e :script :src (page-url ,e path))))
                   ((equal (pathname-type path) "js")
                    (with-element (,e :script :src (page-url ,e path) :defer t))))))
         (with-element (,e :body :class (list (format nil "page-~(~A~)" (page-kind ,p))
                                              (format nil "layout-~(~A~)" (page-layout ,p))))
           (emit-element ,e :a (list :class "skip-link" :href "#main") (navigation-label :skip))
           (page-header ,e ,p)
           (with-element (,e :main :id "main")
             ,@body)
           (page-footer ,e ,p ,s))))))

(defun call-with-doc-layout (emitter sidebar main rail)
  "Write the documentation layout: an aside from the function SIDEBAR, the
page from MAIN, then an aside from RAIL (a function or NIL: no rail).
Each function writes the aside's content with EMITTER."
  (with-element (emitter :div :class "layout")
    (with-element (emitter :aside :class "sidebar" :aria-label (navigation-label :chapter-menu))
      (funcall sidebar))
    (with-element (emitter :div :class "layout-main")
      (funcall main))
    (when rail
      (with-element (emitter :aside :class "rail" :aria-label (navigation-label :on-this-page))
        (funcall rail)))))

(defmacro with-doc-layout ((emitter &key sidebar rail) &body body)
  "Write BODY as the page of the documentation layout (the page kinds of
*PAGE-LAYOUTS* as :DOC): the forms SIDEBAR and RAIL write the content of
the sidebar and of the rail (RAIL NIL or absent: no rail) with EMITTER."
  `(call-with-doc-layout ,emitter
                         (lambda () ,sidebar)
                         (lambda () ,@body)
                         ,(and rail `(lambda () ,rail))))

(defun page-content (page emitter)
  "Write PAGE's content by its page kind or, when its kind has none,
visibly as unrendered."
  (let ((writer (find-page-kind (page-kind page))))
    (if writer
        (funcall writer page emitter)
        (let* ((kind (string-downcase (symbol-name (page-kind page))))
               (fragment (note-site-problem emitter :unrendered (page-node page)
                                            (format nil "No page kind ~A." kind))))
          (with-element (emitter :div :class "unrendered" :id fragment :data-kind kind)
            (emit-element emitter :span '(:class "unrendered-kind") kind))))))

(defun write-page (page site stream)
  "Write PAGE of SITE to STREAM, through the page shell, its ids and
hrefs recorded in the site's records and its problems in its report."
  (let ((emitter (make-emitter stream (page-path page)
                               :records (site-records site) :report (site-site-report site)
                               :page page :site site)))
    (with-page-shell (emitter page site)
      (page-content page emitter))
    (values)))

(defun page-file (page directory)
  "The pathname of PAGE's file under the site's DIRECTORY."
  (merge-pathnames (page-path page) (uiop:ensure-directory-pathname directory)))

;;; about.html

(defun page-about-item (item emitter page site)
  "Write ITEM of a paragraph of *ABOUT-TEXT*."
  (if (stringp item)
      (emit-text emitter item)
      (destructuring-bind (key &optional a b) item
        (ecase key
          (:strong (emit-element emitter :strong '() a))
          (:page (emit-element emitter :a (list :href (href-to (find-page (page-map page) a) page)) b))
          (:file (emit-element emitter :a (list :href (page-url emitter a)) b))
          (:url (emit-element emitter :a (list :href a) b))
          (:repository (emit-element emitter :a (list :href *project-repository*) a))
          (:revision (emit-text emitter (node-field-value (site-document site) :version)))
          (:commit (emit-element emitter :code '() (or (site-commit site) (navigation-label :unknown))))))))

(define-page-kind :about (page emitter)
  (let ((site (emitter-site emitter)))
    (with-element (emitter :article :class "about")
      (emit-element emitter :h1 '() (page-title page))
      (dolist (paragraph *about-text*)
        (with-element (emitter :p)
          (dolist (item paragraph)
            (page-about-item item emitter page site)))))))
