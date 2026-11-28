;;;; src/html/index.lisp
;;;;
;;;; The page kinds of the index pages (docs/site.md, "Index and style"):
;;;; index/index.html lists the groups, each index/<letter>.html lists the
;;;; :index-entry nodes of its group, each entry's text linking to the
;;;; anchors the entries stand at.

(in-package #:cl-ansi-spec/html)

(defparameter *index-texts*
  '(:filter "Filter by prefix"
    :groups "Groups"
    :entries "~D entries"
    :one-entry "1 entry"
    :empty "No entries.")
  "The index pages' own words (the page titles and the group label are
NAVIGATION-LABELs).")

(defun index-text (key)
  (getf *index-texts* key))

(defun index-group-label (page)
  "The heading of the index group PAGE: its letter, or \"Other\"."
  (or (page-label page) (navigation-label :index-other)))

(defun index-terms (entries)
  "Group ENTRIES (index-entry nodes in document order) by their text,
ignoring case, ordered by that text: a list of (text . entries), the text
being the first entry's, the entries in document order."
  (let ((cells '()))
    (dolist (entry entries)
      (let* ((text (node-field-value entry :text))
             (cell (assoc text cells :test #'string-equal)))
        (if cell
            (push entry (cdr cell))
            (push (list text entry) cells))))
    (mapcar (lambda (cell) (cons (car cell) (reverse (cdr cell))))
            (stable-sort (nreverse cells) #'string-lessp :key #'car))))

(defun index-kind-class (entry)
  (format nil "index-kind-~(~A~)" (node-field-value entry :index-kind)))

(defun index-location-title (entry page)
  "The title of the page ENTRY stands on, which names its place."
  (let ((place (page-of entry (page-map page))))
    (if place (page-title place) (navigation-label :unknown))))

(defun index-emit-term (text entries page emitter)
  "Write the list item of one index term: its TEXT linking to the first
of ENTRIES, then a link to each further one, named by its page."
  (with-element (emitter :li :class "index-term" :data-term (string-downcase text))
    (let* ((first-entry (first entries))
           (href (href-to first-entry page))
           (classes (list "index-text" (index-kind-class first-entry))))
      (if href
          (emit-element emitter :a (list :href href :class classes) text)
          (emit-element emitter :span (list :class classes) text)))
    (let ((more (rest entries)))
      (when more
        (emit-text emitter " ")
        (with-element (emitter :span :class "index-more")
          (loop for entry in more
                for href = (href-to entry page)
                for first = t then nil
                do (unless first (emit-text emitter ", "))
                   (let ((title (index-location-title entry page)))
                     (if href
                         (emit-element emitter :a (list :href href) title)
                         (emit-text emitter title)))))))))

(defun index-emit-group-links (page emitter)
  "Write the navigation among the index groups: a link to each, the
current one marked."
  (let ((index (find-page (page-map page) :index-index)))
    (with-element (emitter :nav :class "index-groups" :aria-label (index-text :groups))
      (with-element (emitter :ul)
        (dolist (group (page-items index))
          (with-element (emitter :li)
            (emit-element emitter :a
                          (list :href (href-to group page)
                                :aria-current (and (eq group page) "page"))
                          (index-group-label group))))))))

(define-page-kind :index-group (page emitter)
  (with-element (emitter :article :class "index-group")
    (emit-element emitter :h1 '() (page-title page))
    (index-emit-group-links page emitter)
    ;; The filter works through the script only: hidden until it runs.
    (with-element (emitter :form :class "index-filter" :hidden t :role "search"
                                 :data-empty (index-text :empty))
      (emit-element emitter :label '(:for "index-filter") (index-text :filter))
      (emit-void emitter :input :type "search" :id "index-filter" :autocomplete "off"))
    (let ((terms (index-terms (page-items page))))
      (if terms
          (with-element (emitter :ul :class "index-terms")
            (loop for (text . entries) in terms
                  do (index-emit-term text entries page emitter)))
          (emit-element emitter :p '(:class "index-empty") (index-text :empty))))))

(define-page-kind :index-index (page emitter)
  (with-element (emitter :article :class "index-index")
    (emit-element emitter :h1 '() (page-title page))
    (with-element (emitter :ul :class "index-group-list")
      (dolist (group (page-items page))
        (let ((count (length (page-items group))))
          (with-element (emitter :li)
            (emit-element emitter :a (list :href (href-to group page)) (index-group-label group))
            (emit-text emitter " — ")
            (emit-element emitter :span '(:class "index-count")
                          (if (= count 1)
                              (index-text :one-entry)
                              (format nil (index-text :entries) count)))))))))
