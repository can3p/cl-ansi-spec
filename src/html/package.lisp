;;;; src/html/package.lisp
;;;;
;;;; Phase 5, the HTML site (docs/site.md): the emitter, the page map,
;;;; the renderer table, the site report and the page shell, then the
;;;; renderers and page kinds of each area of the model.  It reads the
;;;; model in process (cl-ansi-spec/model) and uses cl-ansi-spec/export
;;;; only to publish the data beside the pages.

(defpackage #:cl-ansi-spec/html
  (:use #:cl)
  (:local-nicknames (#:model #:cl-ansi-spec/model)
                    (#:exports #:cl-ansi-spec/export)
                    (#:json #:cl-ansi-spec/json)
                    (#:patch #:cl-ansi-spec/patch))
  (:import-from #:cl-ansi-spec/model
                #:*registry* #:*areas* #:node #:node-kind #:node-span #:node-field-value
                #:find-field #:node-fields #:field-name #:field-type #:node-kinds
                #:find-node-declaration #:node-declaration-categories
                #:definition-area #:target #:target-p #:target-kind #:target-id
                #:target-kinds #:target-kind-node #:definition-name
                #:span-file #:span-line)
  (:export
   ;; The emitter and its link records (emit.lisp)
   #:*void-elements* #:emitter #:make-emitter #:emitter-stream #:emitter-path
   #:emitter-records #:emitter-report #:emitter-page #:emitter-site
   #:emitter-phrasing-p
   #:with-element #:emit-element #:emit-void #:emit-text #:emit-doctype
   #:link-records #:make-link-records #:record-file #:recorded-pages
   #:recorded-ids #:link-problem #:link-problem-from #:link-problem-href
   #:link-problem-reason #:link-problems
   #:relative-url #:resolve-url
   ;; The site report (report.lisp)
   #:*site-problem-kinds* #:site-report #:make-site-report #:site-report-problems
   #:site-problem #:site-problem-kind #:site-problem-node #:site-problem-span
   #:site-problem-page #:site-problem-fragment #:site-problem-message
   #:note-site-problem #:site-report-counts #:site-error #:site-error-message #:site-fail
   ;; Site paths, the page map, page kinds and links (pages.lisp)
   #:site-name #:site-name-id
   #:page #:make-page #:page-path #:page-kind #:page-node #:page-label #:page-items #:page-map
   #:page-map-document #:page-map-pages #:build-page-map #:find-page #:page-at
   #:page-of #:node-fragment #:fragment-duplicate-p #:target-node
   #:*page-kinds* #:define-page-kind #:find-page-kind #:page-kinds
   #:href-to
   ;; The renderer table (render.lisp)
   #:*renderers* #:define-renderer #:find-renderer #:renderer-kinds
   #:unrendered-kinds #:render #:render-field #:render-unrendered
   #:placed-attributes #:plain-text
   ;; Labels and fixed texts (texts.lisp)
   #:*site-title* #:*site-name* #:*home-text* #:*home-counts* #:home-text #:*navigation-labels* #:navigation-label #:*entry-kind-labels*
   #:entry-kind-label #:*project-repository* #:*provenance* #:provenance-fact
   #:*about-text*
   ;; The site and the page shell (page.lisp)
   #:site #:make-site #:site-document #:site-build-report #:site-page-map
   #:site-site-report #:site-records #:site-commit #:site-data-files
   #:*page-assets* #:*page-blocking-scripts* #:*page-navigation* #:*page-layouts*
   #:page-layout #:with-doc-layout #:page-title #:with-page-shell #:write-page #:page-file
   ;; Structure and entries (structure.lisp, entries.lisp)
   #:*entry-arrow* #:*entry-no-return-mark*
   ;; Highlighting of Lisp code (highlight.lisp)
   #:lisp-tokens #:highlight-lisp-string #:highlight-code-line
   ;; Math as MathML (math.lisp)
   #:math-write-formula
   ;; sources.html and defects.html (sources.lisp, defects.lisp)
   #:*sources-labels* #:sources-patch-path #:sources-patch-text
   #:*defects-labels* #:defects-group #:defects-group-origin #:defects-group-kind
   #:defects-group-items #:defects-groups #:defects-group-id
   ;; The index pages (index.lisp)
   #:*index-texts* #:index-terms
   ;; Symbol search (search.lisp)
   #:*search-index-path* #:search-records #:search-index #:write-search-index
   ;; Documentation pages (markdown.lisp, docs.lisp)
   #:markdown-error #:markdown-error-file #:markdown-error-line #:markdown-error-detail
   #:markdown-document #:markdown-document-blocks #:markdown-document-headings
   #:read-markdown #:read-markdown-file #:markdown-code-blocks #:markdown-emit
   #:markdown-emit-blocks #:markdown-inline-text #:docs-resolve-href
   #:*markdown-code-renderer* #:*markdown-link-resolver*
   #:*guide-pages* #:guide-entry #:guide-document #:*data-page-path* #:*site-data-directory* #:site-data-path #:*data-texts*
   ;; The whole site (site.lisp)
   #:*site-data-files* #:write-site))
