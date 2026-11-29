;;;; tests/html/pages.lisp
;;;;
;;;; Tests of the site paths and the page map on a document made by hand:
;;;; the site-name encoding, which nodes have pages and fragments, the
;;;; page every node is on, the index and glossary pages, the page kinds,
;;;; and HREF-TO from one page to every kind of target.

(in-package #:cl-ansi-spec/tests)

(define-test pages
  :parent html
  :description "Site names, the page map and HREF-TO.")

(define-test pages-site-names
  :parent pages
  (is string= "_2Aprint-base_2A" (html:site-name "*print-base*"))
  (is string= "1_2B" (html:site-name "1+"))
  (is string= "1-" (html:site-name "1-"))
  (is string= "_43ar" (html:site-name "Car"))
  (is string= "a_5Fb_2Fc_2Ed" (html:site-name "a_b/c.d"))
  (is string= "na_C3_AFve" (html:site-name "naïve"))
  (is string= "_E2_80_94" (html:site-name "—"))
  (dolist (id '("*print-base*" "1+" "Car" "a_b/c.d" "naïve" "—" "x y" "ChapOne/fig-2" ""))
    (is string= id (html:site-name-id (html:site-name id))))
  ;; Only a site name decodes.
  (dolist (name '("_2" "_ZZ" "_2a" "a~2" "a b" "A"))
    (fail (html:site-name-id name))))

(define-test pages-repeats
  :parent pages
  :description "A repeated fragment or page name gets a ~N suffix, which no
site name holds: it never meets another node's name."
  (let* ((document (pages-test-node
                    :document :version "1"
                    :chapters
                    (list (pages-test-node
                           :chapter :id "C" :number "1" :title '("C")
                           :children
                           (list (pages-test-node :section :id "S" :level 1 :title '("S")
                                                  :children
                                                  (list (pages-test-node :section :id "a" :level 2)
                                                        (pages-test-node :section :id "a" :level 2)
                                                        (pages-test-node :section :id "a-2" :level 2)))
                                 (pages-test-node :dictionary-entry :id "car" :names '("car"))
                                 (pages-test-node :dictionary-entry :id "car" :names '("car")))))))
         (map (html:build-page-map document))
         (sections (list (pages-test-find document :section 1) (pages-test-find document :section 2)
                         (pages-test-find document :section 3)))
         (entries (list (pages-test-find document :dictionary-entry 0)
                        (pages-test-find document :dictionary-entry 1))))
    (is equal '("sec-a" "sec-a~2" "sec-a-2") (mapcar (lambda (s) (html:node-fragment s map)) sections))
    (is equal '(nil t nil) (mapcar (lambda (s) (html:fragment-duplicate-p s map)) sections))
    (is equal '("entries/car.html" "entries/car~2.html")
        (mapcar (lambda (e) (html:page-path (html:page-of e map))) entries))
    (is equal '(nil t) (mapcar (lambda (e) (html:fragment-duplicate-p e map)) entries))
    ;; The first of the two is the target.
    (is eq (first entries) (html:target-node (model:make-target :entry "car") map))))

(defun pages-test-node (kind &rest initargs)
  "A node of KIND with INITARGS, its span at line 1 of test.tex."
  (apply #'model:make-node kind :span (test-span 1 0 1) initargs))

(defun pages-test-document ()
  "A small document: a simple chapter; chapter 1 with a paragraph, a
level-1 section holding a level-2 section (two figures sharing an id,
index entries) and an entry; a glossary chapter of two groups."
  (flet ((n (kind &rest initargs) (apply #'pages-test-node kind initargs)))
    (n :document
       :version "15.17"
       :front-matter (list (n :chapter :id "Credits" :title '("Credits")))
       :chapters
       (list (n :chapter :id "ChapOne" :number "1" :title '("Introduction")
                :children
                (list (n :paragraph :content (list "See " (n :term-ref :text "car")))
                      (n :section :id "Scope" :number "1.1" :level 1 :title '("Scope")
                         :children
                         (list (n :section :id "Scope/1" :number "1.1.1" :level 2
                                  :title '("More")
                                  :children
                                  (list (n :figure :id "FigA" :number "1-1")
                                        (n :figure :id "FigA" :number "1-2")
                                        (n :index-entry :index-kind :ref :text "car")
                                        (n :index-entry :index-kind :ref :text "car")
                                        (n :index-entry :index-kind :ref :text "*x*")))
                               (n :dictionary-entry :id "car" :names '("car" "cdr")
                                  :entry-kind :accessor
                                  :parts (list (n :part :title "Notes" :none t)))))))
             (n :chapter :id "ChapGlossary" :number "26" :title '("Glossary")
                :children
                (list (n :section :id "Glossary" :number "26.1" :level 1 :title '("Glossary")
                         :children
                         (list (n :glossary-group :letter "C"
                                  :entries (list (n :glossary-entry :id "car" :term "car")
                                                 (n :index-entry :index-kind :term
                                                    :text "Cons")))
                               (n :glossary-group :letter "A"
                                  :entries (list (n :glossary-entry :id "Car"
                                                    :term "Car")))))))))))

(defun pages-test-find (document kind &optional (n 0))
  "The Nth node of KIND in DOCUMENT."
  (let ((found '()))
    (model:walk-nodes (lambda (node) (when (eq (model:node-kind node) kind) (push node found)))
                      document)
    (nth n (nreverse found))))

(define-test pages-map
  :parent pages
  (let* ((document (pages-test-document))
         (map (html:build-page-map document)))
    (is equal '("index.html" "chapters/_43redits.html" "chapters/_43hap_4Fne.html"
                "sections/_53cope.html" "entries/car.html" "chapters/_43hap_47lossary.html"
                "sections/_47lossary.html" "glossary/c.html" "glossary/a.html"
                "glossary/index.html" "index/index.html" "index/c.html" "index/other.html"
                "guide/overview.html" "guide/lisp.html" "guide/json.html" "guide/consuming.html"
                "guide/model-reference.html" "data.html" "about.html" "sources.html" "defects.html")
        (mapcar #'html:page-path (html:page-map-pages map)))
    (is eq :defects (html:page-kind (car (last (html:page-map-pages map)))))
    (is eq document (html:page-node (html:find-page map :document)))
    (is eq (html:find-page map :about) (html:page-at map "about.html"))
    ;; The page every node is on: its own, or its nearest ancestor's.
    (let ((term (pages-test-find document :term-ref))
          (sub (pages-test-find document :section 1))
          (part (pages-test-find document :part)))
      (is string= "chapters/_43hap_4Fne.html" (html:page-path (html:page-of term map)))
      (is string= "sections/_53cope.html" (html:page-path (html:page-of sub map)))
      (is string= "entries/car.html" (html:page-path (html:page-of part map)))
      (false (html:node-fragment term map))
      (is string= "sec-_53cope_2F1" (html:node-fragment sub map)))
    ;; Fragments, and their repeats.
    (let ((first (pages-test-find document :figure 0))
          (second (pages-test-find document :figure 1)))
      (is string= "fig-_46ig_41" (html:node-fragment first map))
      (is string= "fig-_46ig_41~2" (html:node-fragment second map))
      (false (html:fragment-duplicate-p first map))
      (true (html:fragment-duplicate-p second map)))
    (let ((first (pages-test-find document :index-entry 0))
          (second (pages-test-find document :index-entry 1)))
      (is string= "idx-car" (html:node-fragment first map))
      (is string= "idx-car~2" (html:node-fragment second map))
      (false (html:fragment-duplicate-p second map)))
    (is string= "g-car" (html:node-fragment (pages-test-find document :glossary-entry 0) map))
    (is string= "g-_43ar" (html:node-fragment (pages-test-find document :glossary-entry 1) map))))

(define-test pages-index-and-glossary
  :parent pages
  (let* ((document (pages-test-document))
         (map (html:build-page-map document))
         (index (html:find-page map :index-index)))
    (is equal '("index/c.html" "index/other.html")
        (mapcar #'html:page-path (html:page-items index)))
    (is equal '("C" nil) (mapcar #'html:page-label (html:page-items index)))
    (is equal '("car" "car" "Cons")
        (mapcar (lambda (entry) (model:node-field-value entry :text))
                (html:page-items (first (html:page-items index)))))
    (is equal '("*x*")
        (mapcar (lambda (entry) (model:node-field-value entry :text))
                (html:page-items (second (html:page-items index)))))
    (is equal '("C" "A")
        (mapcar (lambda (page) (model:node-field-value (html:page-node page) :letter))
                (html:page-items (html:find-page map :glossary-index))))))

(define-test pages-href-to
  :parent pages
  (let* ((document (pages-test-document))
         (map (html:build-page-map document))
         (chapter (html:find-page map :chapter))
         (scope (html:page-at map "sections/_53cope.html"))
         (entry (html:page-at map "entries/car.html")))
    (flet ((target (kind id) (model:make-target kind id)))
      (is string= "../entries/car.html" (html:href-to (target :entry "car") chapter))
      (is string= "car.html" (html:href-to (target :entry "car") entry))
      (is string= "../glossary/c.html#g-car" (html:href-to (target :glossary "car") entry))
      (is string= "../glossary/a.html#g-_43ar" (html:href-to (target :glossary "Car") entry))
      (is string= "#sec-_53cope_2F1" (html:href-to (target :section "Scope/1") scope))
      (is string= "../sections/_53cope.html" (html:href-to (target :section "Scope") entry))
      (is string= "_43hap_4Fne.html" (html:href-to (target :chapter "ChapOne") chapter))
      (is string= "../sections/_53cope.html#fig-_46ig_41" (html:href-to (target :figure "FigA") entry))
      (false (html:href-to (target :entry "cadr") entry))
      (false (html:href-to nil entry))
      (is string= "../index.html" (html:href-to (html:find-page map :document) entry))
      (is string= "../about.html" (html:href-to (html:find-page map :about) entry))
      (is string= "../sections/_53cope.html#idx-car~2"
          (html:href-to (pages-test-find document :index-entry 1) entry))
      (is eq (pages-test-find document :dictionary-entry)
          (html:target-node (target :entry "car") map)))))

(define-test pages-kinds
  :parent pages
  (let ((html:*page-kinds* (make-hash-table)))
    (html:define-page-kind :about (page emitter)
      (html:emit-text emitter (html:page-path page)))
    (is equal '(:about) (html:page-kinds))
    (is string= "about.html"
        (with-output-to-string (stream)
          (funcall (html:find-page-kind :about)
                   (html:make-page "about.html" :about)
                   (html:make-emitter stream "about.html"))))
    (false (html:find-page-kind :sources))))
