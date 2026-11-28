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
pages note their problems in, and the link RECORDS every page shares."
  (document nil :read-only t)
  (build-report nil :read-only t)
  (commit nil :read-only t)
  (page-map nil :read-only t)
  (site-report nil :read-only t)
  (records nil :read-only t))

(defparameter *page-assets* '("assets/site.css" "assets/filter.js")
  "The site paths of the stylesheet and the script every page links,
copied from src/html/assets/.")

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
        (:sources (navigation-label :sources))
        (:defects (navigation-label :defects))))))

;;; The shell

(defparameter *page-navigation*
  '((:contents . :document) (:glossary . :glossary-index) (:index . :index-index)
    (:sources . :sources) (:defects . :defects))
  "The header's navigation: each label's key, then the kind of the page
it links.")

(defun page-url (emitter path)
  "The relative URL of the site PATH from EMITTER's page."
  (relative-url (emitter-path emitter) path))

(defun page-header (emitter page)
  "Write the header of PAGE: the site's title and the navigation."
  (let ((map (page-map page)))
    (with-element (emitter :header :class "site-header")
      (emit-element emitter :a (list :class "site-title" :href (href-to (find-page map :document) page))
                    *site-title*)
      (with-element (emitter :nav :class "site-nav" :aria-label "Site")
        (with-element (emitter :ul)
          (loop for (key . kind) in *page-navigation*
                for target = (find-page map kind)
                do (with-element (emitter :li)
                     (emit-element emitter :a
                                   (list :href (href-to target page)
                                         :aria-current (and (eq target page) "page"))
                                   (navigation-label key)))))))))

(defun page-commit-url (commit)
  "The URL of COMMIT in this repository."
  (format nil "~A/commit/~A" *project-repository* commit))

(defun page-footer (emitter page site)
  "Write the footer of PAGE: the draft's revision, the build's commit,
the link to about.html."
  (with-element (emitter :footer :class "site-footer")
    (with-element (emitter :p)
      (emit-text emitter (format nil "~A ~A · " (navigation-label :revision)
                                 (node-field-value (site-document site) :version)))
      (let ((commit (site-commit site)))
        (emit-text emitter (format nil "~A " (navigation-label :commit)))
        (if commit
            (emit-element emitter :a (list :href (page-commit-url commit) :class "commit")
                          (subseq commit 0 (min 12 (length commit))))
            (emit-element emitter :span '(:class "commit") (navigation-label :unknown))))
      (emit-text emitter " · ")
      (emit-element emitter :a (list :href (href-to (find-page (page-map page) :about) page))
                    (navigation-label :about)))))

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
           (emit-void ,e :link :rel "stylesheet" :href (page-url ,e (first *page-assets*)))
           (with-element (,e :script :src (page-url ,e (second *page-assets*)) :defer t)))
         (with-element (,e :body :class (format nil "page-~(~A~)" (page-kind ,p)))
           (page-header ,e ,p)
           (with-element (,e :main :id "main")
             ,@body)
           (page-footer ,e ,p ,s))))))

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
