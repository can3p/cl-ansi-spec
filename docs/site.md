# The HTML site

A static site of our own design, generated from the document model
([model](model.md)) and published with the exports beside it.  It is one
consumer of the model: nothing in `src/model/` or `src/export/` is shaped
for it.  Package `cl-ansi-spec/html` (`src/html/`, tests `tests/html/`).

| File | Holds | Section |
|------|-------|---------|
| `src/html/emit.lisp` | the emitter, the link records, relative URLs | [The emitter](#the-emitter) |
| `src/html/report.lisp` | the site report, `note-site-problem` | [The site report](#the-site-report) |
| `src/html/pages.lisp` | `site-name`, the page map, `page-of`, page kinds, `href-to` | [Site paths](#site-paths), [Pages](#pages), [Links](#links) |
| `src/html/render.lisp` | the renderer table, `render`, the fallback, `placed-attributes`, `plain-text` | [Renderers](#renderers) |
| `src/html/texts.lisp` | the site's own words: labels, entry-kind labels, provenance facts, the about text | [Labels and texts](#labels-and-texts) |
| `src/html/page.lisp` | the `site`, page titles, the page shell, `write-page`, about.html | [The page shell](#the-page-shell) |
| `src/html/structure.lisp`, `src/html/entries.lisp` | structure and entries | [Structure and entries](#structure-and-entries) |
| `src/html/blocks.lisp`, `src/html/tables.lisp`, `src/html/bnf.lisp` | blocks, tables, BNF | [Blocks](#blocks) |
| `src/html/inlines.lisp` | inlines and references | [Inlines](#inlines) |
| `src/html/glossary.lisp` | the glossary | [Glossary](#glossary) |
| `src/html/math.lisp` | math as MathML | [Math](#math) |
| `src/html/index.lisp`, `src/html/assets/` | the index pages, the stylesheet and the script | [Index and style](#index-and-style) |
| `src/html/sources.lisp`, `src/html/defects.lisp` | sources.html, defects.html | [Sources and defects](#sources-and-defects) |
| `src/html/markdown.lisp`, `src/html/docs.lisp` | the Markdown reader, the documentation pages, data.html | [Documentation pages](#documentation-pages) |
| `src/html/site.lisp`, `tools/site.lisp` | `write-site`, `make site` | [The whole site](#the-whole-site) |

## Rules

- **Published with its defects.**  The site is built and deployed from
  the model as it is.  An unresolved reference, a recovered TeX error, a
  node without a renderer, any problem of the build report or of the
  site report is rendered visibly where it stands and listed on
  `defects.html`; it never stops the build or the deploy.  The suite
  pins the counts (a ratchet: a change that lowers one re-pins it, one
  that raises it fails), so the list only shrinks as patches and fixes
  land.  Only the site's own invariants fail the build: an internal
  `href` without its page or id, a malformed page.
- **Nothing from the HyperSpec** (`AGENTS.md`).  Structure, navigation,
  URLs, page names, markup and style are designed from the model alone;
  no HyperSpec page is opened for them.  Every grouping the site shows
  is one the sources make: chapters and sections, the glossary's letter
  groups, the sources' own index (`:index-entry` nodes).  Every word a
  page shows comes from the model or from `src/html/texts.lisp`.
- **In process, no dependency.**  The package reads the model as CLOS
  nodes (`walk-nodes`, the registry's introspection) and uses
  `cl-ansi-spec/export` only to publish the data.  The emitter is our
  own.
- **No inline style, classes by meaning.**  A class names what an
  element is (`term-ref`, `param`, `unrendered`), never how it looks.
- **Spans.**  The element of a section, entry, figure or glossary entry
  carries `data-src="<file>:<line>"`, the patched tree's coordinates;
  there is no source viewer.

## The emitter

`src/html/emit.lisp`.  Elements are written only through the emitter,
as HTML5, every text and attribute escaped, so every page is well
formed by construction; a page is streamed to its file, never held as a
tree.  Pages are UTF-8, start `<!doctype html>`, `lang="en"`.

- `(make-emitter stream path &key records report page site)`: writes
  the page at the site path `path` (`"entries/car.html"`) to `stream`;
  `records` the site's link records, `report` its site report, `page`
  and `site` the page-map page and the `site` the layers above read
  (`emitter-page`, `emitter-site`).
- `(with-element (emitter tag &rest attributes) body…)`,
  `(emit-element emitter tag attributes &optional text)`,
  `(emit-void emitter tag &rest attributes)`, `(emit-text emitter
  text)`, `(emit-doctype emitter)`.  A tag or attribute name is a
  keyword in the standard case (`:div`, `:data-src`).  An attribute
  value is a string, an integer, a list of strings (a class list), `t`
  (a bare boolean attribute) or `nil` (left out).  Refused, as errors:
  `:style`, a void element (`*void-elements*`, listed once) given
  content or a non-void one written void, text inside `script` or
  `style`, an end tag that is not the innermost open element's.
- `(emitter-phrasing-p emitter)`: true inside phrasing content (a `p`,
  a `span`, a heading, …), where a renderer writes no block.
- Newlines are written after block-level elements, for whoever reads the
  file, and never inside a `pre`.

**Link records.**  While pages are written the emitter records every
`id` and every internal `href`/`src` (one without a scheme) in the
`link-records` all pages share; no page is parsed back.
`(record-file records path)` declares a file of the site that is not a
page (an asset, a data file).  `(link-problems records)` lists every
violation, as `link-problem`s (`from`, `href`, `reason`): an id written
twice on a page, an href to no page or file, a fragment that is no id of
its page, a fragment into a file, an href above the site's root.
`(relative-url from to &optional fragment)` and `(resolve-url from
href)` convert between site paths and relative URLs.

## Site paths

`(site-name id)` (`src/html/pages.lisp`) turns an id into a file name or
fragment by one injective, reversible encoding, never the export's
file-name rule (which maps `1+` and `1-` to one name): of the id's UTF-8
octets, `a`–`z`, `0`–`9` and `-` stay, every other one becomes `_XX`
(two upper-case hex digits).  Names differing only by case stay apart on
case-insensitive file systems: `*print-base*` → `_2Aprint-base_2A`,
`Car` → `_43ar`.  `(site-name-id name)` decodes.
`tests/html/site-names.lisp` encodes every id of the whole model and
finds no two of one target kind that collide, even ignoring case.

## Pages

The **page map** (`(build-page-map document)`, built once before any
page is written) says where every node is rendered.  Nodes with a page of
their own:

| Node | Page |
|------|------|
| the document | `index.html` |
| a chapter | `chapters/<site-name id>.html` |
| a section of level 1 | `sections/<site-name id>.html`, every section below it on the same page |
| a dictionary entry, wherever it stands | `entries/<site-name id>.html`; the page of its container lists it |
| a glossary group | `glossary/<site-name of the letter in lower case>.html` |

and the pages of no node: `glossary/index.html` (its items the group
pages), `index/index.html` (its items the index group pages), one
`index/<letter>.html` per letter some index entry's text begins with
(case ignored) and `index/other.html` for the rest (the items of each:
its `:index-entry` nodes, in document order), the documentation pages
(`guide/*.html`) and `data.html` ([Documentation pages](#documentation-pages)), `about.html`,
`sources.html`, `defects.html`.  `page-map-pages` gives them in the
order they are written: the node pages in document order, then the
glossary's and the index's pages, about, sources, and defects last.

A `page` has a `page-path`, a `page-kind` (the node's kind, or
`:glossary-index`, `:index-index`, `:index-group`, `:guide`, `:data`,
`:about`, `:sources`, `:defects`), a `page-node`, a `page-label` (an index group's letter, NIL
for the rest), `page-items` and `page-map`.  `(find-page map kind)`
gives the first page of a kind, `(page-at map path)` the page at a
path, `(page-of node map)` the page any node is rendered on (its own, or
its nearest ancestor's), `(target-node target map)` the node a resolved
reference points to.

**Fragments.**  Sections below level 1, figures, glossary entries and
index entries live on their page under the fragment
`<prefix>-<site-name>` (`node-fragment`): `sec-` and `fig-` and `g-` of
the id, `idx-` of the entry's text.  A second one on the same page gets
a numbered suffix `~2`, `~3` (no site name holds a `~`, so a repeat never
meets another node's fragment); for a section, figure or glossary entry
that is a defect, `fragment-duplicate-p`, which `placed-attributes`
notes as `:duplicate-fragment` (two nodes of one target kind sharing an
id, which the model reports too).  A node whose page path is taken
likewise gets the path's first free repeat (`entries/car~2.html`) and
is a `:duplicate-fragment`; the first of them is the target of its id.  An index entry may repeat on a page
without a defect: the sources index one name at several places of one
page.

**Page kinds.**  `(define-page-kind kind (page emitter) body…)`
registers the writer of the pages of a kind: `body` writes the page's
content inside the page shell.  Each area's file defines the page kinds
of its area; the site build only runs them.  A page whose kind has no
writer is written visibly as unrendered (a `div class="unrendered"`
naming the kind), an `:unrendered` problem.

## Links

`(href-to target from-page)` gives the relative URL, with its fragment,
from the page `from-page` to `target`: a resolved reference (a `target`
of any target kind the registry declares: `:entry`, `:glossary`,
`:chapter`, `:section`, `:figure`), a `page`, or a node of the map.  It
gives NIL for NIL or for a target with no place: a reference whose
`:target` is nil renders as its text in a `class="unresolved"` span,
never a link, with the id `note-site-problem` gives it.  The shell's
navigation goes through `href-to` too; the site build checks every
recorded `href` against the pages and ids recorded (`link-problems`).

## Renderers

`src/html/render.lisp`.  Renderers are an extension table, not a
`case`: `(define-renderer kind (node emitter) body…)`, one form per node
kind in its area's file.  A kind has exactly one renderer: a second file
defining one for it is an error.

- `(render item emitter)`: a string as escaped text, a list item by
  item, a node by its kind's renderer; NIL writes nothing.
  `(render-field node field emitter)` renders one field's value.
- A node without a renderer is never skipped: `render-unrendered`
  writes it as a `div` (a block kind, where a block may stand) or a
  `span`, `class="unrendered"`, `data-kind` its kind, showing its kind's
  name and then its children rendered (the fields holding nodes or
  inlines), and notes it as `:unrendered`.
- `(placed-attributes node emitter)`: the attributes of the element
  that is a placed node: its fragment as `:id`, and for a section,
  entry, figure or glossary entry `:data-src`.  Call it once per node.
- `(plain-text items)`: the text of inlines, for titles.
- **The ratchets.**  `tests/html/unrendered-<area>.sexp`, one per area
  of `src/model/nodes-<area>.lisp`, lists the kinds of the area without
  a renderer; `tests/html/render.lisp` checks each lists exactly those.
  A step that adds a renderer takes its kind out of the file; no kind is
  ever added.  `(unrendered-kinds area)` gives the list.
- **Tests.**  A renderer's test builds a real range of spec lines with
  `build-fixture` (as the model's tests do) and asserts the markup it
  renders; a hand-made node stands in only where no spec range has the
  case.  The whole-site test covers every page of the whole model.

## The site report

`src/html/report.lisp`.  `(note-site-problem emitter kind node message
&key fragment)` records a problem of the page `emitter` writes, at
`node` (its span), and returns the fragment that locates it there:
`fragment` when given (the element already has an id), else a fresh
`defect-<n>`, numbered in the order problems are noted (pages are
written in page-map order, so it is stable between builds of one
model), which the caller puts on the element it writes.  The kinds
(`*site-problem-kinds*`): `:unresolved-reference` (each reference
rendered unresolved; its message the build report's reason for it),
`:unrendered`, `:duplicate-fragment`.  `site-report-problems` gives
them in order (`site-problem-kind`, `-node`, `-span`, `-page`,
`-fragment`, `-message`), `site-report-counts` by kind.

A fault of the site's own registries or documents is not a problem of the
report but a `site-error` (`site-fail` signals it, with a message): a
dead link in a guide, a label or text no table has, two pages at one
path.  It stops the build.  Errors of the emitter are plain errors (a fault
of the page kind's code), and `markdown-error` names a file and a line.

## The page shell

`src/html/page.lisp`.  `(make-site document &key build-report commit)`
makes what one build shares: the document, the build report, the
commit, the page map, the site report (`site-site-report`) and the link
records (`site-records`).  `(write-page page site stream)` writes a page
through the shell (`with-page-shell`): the head (charset, viewport,
`<title>` from `page-title`, then the stylesheet and the scripts of
`*page-assets*`, all from `src/html/assets/`: `site.css`; `theme.js`,
loaded without `defer` so that a stored theme shows at first paint, as
`*page-blocking-scripts*` says; `filter.js`; `sidebar.js`), a skip link,
the header (`header.site-header`: the logo mark and `*site-name*` as
`a.site-title`; `nav.site-nav` from `*page-navigation*`; the search link
`a.search-open` to the index page, for a later script to intercept, with
its `kbd` hint; the theme button `button.theme-toggle`, `hidden` until
`theme.js` runs), `main` with the page kind's content, and the footer
(`footer.site-footer`: links to defects, sources, about and the
repository, the draft's revision and the build's commit linked to this
repository).  `*page-navigation*` is the list of header entries, each
(label-key page-kind . member-kinds): the link is `aria-current="page"` on the one
page it targets (the first of that kind: of the guides, the overview) and
`aria-current="true"` on every other page of a member kind (the other guides); a new
section of the site is one more entry and one label in
`*navigation-labels*`; a page that does not exist must not be listed
(the link check fails the build).  `(page-file page directory)` is the
page's pathname under the site's directory.  The page kind `:about` is
defined here; its text is `*about-text*`.

**Layouts.**  The body has the classes `page-<kind>` and
`layout-<home|doc|text>`, from `*page-layouts*` (`page-layout`; a kind
not listed is `:text`, one column of 48rem).  A kind in the `:doc`
layout writes its content with `(with-doc-layout (emitter :sidebar form
:rail form) body)`: `div.layout` holding `aside.sidebar`,
`div.layout-main` (the page) and `aside.rail` (empty, so hidden, when
its form writes nothing).  On wide screens the sidebar and the rail are
sticky columns; under 68rem the rail is hidden, under 52rem the
sidebar goes below the page.  Chapters, level-1 sections and entries
use `structure-sidebar` (the chapter's contents link, its sections, and
under each dictionary section's heading its entries, the page's own
marked `aria-current="page"`), `structure-breadcrumbs` and
`structure-sibling-links`.  The theme is a `data-theme` attribute of the
root element, set by `theme.js` (stored in `localStorage`, every access
guarded); the stylesheet follows `prefers-color-scheme` when the
attribute is absent.

## Labels and texts

`src/html/texts.lisp` holds every word of the site that is not the
model's: `*site-title*` and `*site-name*` (beside the logo); the navigation, shell and
footer labels (`navigation-label`: Standard, Contents, Glossary, Index,
Sources, Defects, About, the search link's words, the landmarks' names,
Previous and Next, the issue marks' titles, "Other" for the index page
of the rest, "None." for a part the sources leave empty); the words of
the home page (`home-text`: headline, lede, the two buttons, the
headings; `*home-counts*`, the node kinds its card counts); the label of each entry kind, the `\ftype` text the
sources give it (`entry-kind-label`, "Standard Generic Function";
`tests/html/page.lisp` checks each is a `\ftype` of `spec/tex/`); the
facts of `spec/PROVENANCE.md` that `sources.html` states
(`provenance-fact`; the test checks each is still there) and
`*project-repository*`; the text of `about.html` (what the site is, how
it is built, its defects and patches, the data files, the revision and
commit of the build).  An entry's kind is shown by its label, a part by
its `:title`, section and figure numbers as the model holds them.

## Structure and entries

`src/html/structure.lisp`, `src/html/entries.lisp`.  Both areas have
every renderer (their ratchets are empty).

- **Headings.**  A heading shows the node's number (a `span
  class="number"`; none for a simple chapter) and its title (`span
  class="title"`); the page's own node is the `h1`, a section below it
  one level down per `:level` (`h2` … `h5`).  No word is added ("Chapter"
  is not in the sources' headings, only the number).
- **The home page.**  The document page (`index.html`, layout `home`):
  `header.hero` (the revision and commit as a badge, the headline, the
  lede, the buttons "Read the standard" to the chapter grid and "Use the
  data" to data.html (found in the page map, so it never dangles when
  `data/` is not written), and `div.hero-card` counting the
  sections, dictionary entries, glossary entries and index entries of the
  model), the grid of numbered chapters (`ol.chapter-grid`, from the
  model), the contents table and the cover blocks.
- **Contents.**  The contents table is an `ol class="contents"` of the front matter
  and chapters, each with its level-1 sections.  A chapter page renders
  the blocks before its first section and lists its level-1 sections (their
  pages); a level-1 section page renders the section whole, every
  subsection inline as a `section class="section level-N"` with its
  fragment, after a contents table of its subsections linking to
  those fragments.  A dictionary section lists its entries as links (an
  entry has its page) with the label of the entry kind, never inline;
  any other child with a page of its own (the glossary's groups, in
  its section) is likewise a link to that page (`ul class="page-list"`,
  named by the page's title), never rendered twice.
- **Previous and next.**  A chapter, a level-1 section and an entry link
  (`nav class="siblings"`: two cards `a rel="prev"` / `a rel="next"`, each a
  `span.sibling-direction` (arrow, "Previous" / "Next") and a
  `span.sibling-title`, the sibling page's title) to the siblings before and after it: chapters
  (front matter first), a chapter's level-1 sections, a dictionary
  section's entries.
- **Entries.**  `article class="entry"`: the entry kind by its label (`p
  class="entry-kind kind-<kind>"` around `span.kind-badge`), the `h1`
  holding each name (`span class="name"`, separated by
  `span.name-separator`), the content before the first part, and the
  parts in order: `section class="part part-<title slug>"` with the id
  `part-<slug>` (a repeated title gets `-2`; the rail links it), the title as `h2`, "None."
  (`p class="none"`) for a part the sources leave empty, then its
  content (a part that says None may still have some).
- **The rail of an entry** lists its parts (`#part-…`), then "This entry":
  the source span and the issues marked in it.  The sidebar of a page
  lists the chapter's sections and dictionary entries; breadcrumbs are
  Standard, the chapter and, for an entry, its dictionary section.
- **Issue marks.**  `issue-start` is a `span.issue-marker` reading
  "issue NAME", `issue-end` a small arrow; both carry `data-issue` and a
  title naming the issue.
- **Signatures** read as the sources set them (`\Defun` and its kin,
  `setup-document.tex`): one `div class="syntax-line"` per name, so a
  multi-name signature is one line each, sharing lambda list and values.
  An operator: the name, its lambda list (`span class="lambda-list"`), an
  arrow `→` (`\EV`) and its values (`span class="values"`); `:no-return`
  adds the bar of `\NoReturn` (`span class="no-return"`,
  `aria-hidden`) and `data-no-return` on the signature.  The operator kind
  is `data-operator`; the sources set a generic function or method
  like a function, so no kind changes the markup.  The `\Defun…Newline`
  variants (values on a line of their own) are not told apart by the
  model and read on one line.  A setf form: `(setf (name lambda-list)
  new-value)`.  A variable: its name (`class="constant"` for a
  constant, as the sources set both alike).  A type: `(name syntax)`,
  its syntax inlines (their line breaks `:bnf-break`) as the BNF renderers render them
  ("Blocks").
  A BNF one-or-more writes its `+` once (the content holds it).
  `\DefunMultiAccessorWithValues` gives an operator and a setf
  signature, two adjacent blocks; the rule between the two columns is
  not kept.

## Blocks

`src/html/blocks.lisp`, `tables.lisp`, `bnf.lisp`.  One renderer per
kind of the three areas; markup by meaning, no inline style.

- **Paragraph** `p`.  **Code block** `<pre class="code-block"><code>`:
  the lines exactly as the model holds them, joined by one newline, a
  blank line kept, nothing added after the last (the emitter writes no
  line break inside a `pre`).
- **Highlighting** (`src/html/highlight.lisp`).  Every code block is
  tokenized as Lisp at build time, no JavaScript; code blocks carry no
  language marker, so the tokenizer is total (never an error, the token
  texts always concatenate to the text) and non-Lisp text merely gets
  fewer spans.  `(lisp-tokens string &optional state)` gives the tokens
  `(kind . text)` and the state at the end (NIL, `:string`, or the depth
  of an open `#| |#`).  Spans: `tok-paren` (a run of parentheses),
  `tok-string` (strings and `#\x` characters), `tok-comment` (`;` and
  `#| |#`), `tok-keyword` (`:test`, `&rest`), `tok-number`, `tok-quote`
  (`'` `` ` `` `,` `,@` `#'`); a symbol is plain text, or, when its
  lower-cased name is a name of a dictionary entry, `<a class="tok-std">`
  to that entry (`href-to`, so link-checked like any other).  The state
  flows from line to line (a multi-line string or comment), and across an
  inline node, which is rendered as always and breaks the token it
  stands in.  After an evaluates-to arrow (`:evaluates-to`,
  `:may-evaluate-to`, `:does-not-evaluate-to`) the rest of the line is
  rendered untokenized in a `span.tok-result`.
  `(highlight-lisp-string string emitter)` writes a plain string (a
  fenced Markdown block) the same way inside the caller's `pre`/`code`.
- **Item list** `<ul class="item-list">`; an item is `<li class="item">`
  with its label in `span.item-label` (absent when the item has none)
  and its blocks in `div.item-body`.  A `ul` admits only `li`, so what
  stands between items (anchors, notes) goes into an `li.list-anchor` of
  its own.  The bullet or letter is the label's, not a list marker.
- **Notes** (`:editor-note`, `:reviewer-note`), never dropped.  As a
  block a `details.note.<kind>`, its `summary` the note kind's name,
  closed when the node is `:hidden`, open when it is not.  Inside a
  paragraph, where a `details` may not stand, a `span.note.<kind>` with
  a `span.note-label`, marked `data-hidden="true"` when hidden so that
  the stylesheet may fold it.  The two names ("Editor's note",
  "Reviewer's note") are `*block-note-labels*`.
- **Table** `table.table`: the first row, when the model says it is
  the row of column headings, in a `thead` of `th scope="col"`, the rest
  in a `tbody` of `td`; a cell spanning columns has `colspan`; an empty
  cell is an empty element, so the columns line up.
- **Figure** `figure.figure` with the fragment and `data-src`
  `placed-attributes` gives, its content, then a `figcaption` holding
  `span.figure-number` ("Figure 4-7.", the word being
  `*table-figure-label*`) and the caption.
- **BNF rule** `div.bnf-rule`: `span.bnf-name`, ` ::= `, then
  `span.bnf-definition`; a break is a `br`.  The notation inlines each
  write the glyphs the model leaves to the renderer, inside a
  `span.bnf.<kind>` (`bnf-optional` `[ ]`, `bnf-zero-or-more` a
  trailing `*`, `bnf-parenthesized` `( )`, `bnf-bracketed` `[ ]` in a
  `code`, `bnf-one-or-more` and `bnf-repeat-previous` a `sup` `+`,
  `bnf-required` a `sup` `1`, `bnf-indirection` a down arrow and the
  name as `span.param`, `bnf-caret` `^`, `angle-name` angle brackets).
  A **group** and an **interleave** write none: their braces and double
  brackets are math nodes in their content (the model's own spans show
  \curly and \interleave set them so), so they render with the math
  renderers ("Math").

## Inlines

`src/html/inlines.lisp`; every kind of the area has a renderer (its
ratchet is empty).  Class names say what the element is.

- **By meaning.**  `:param` `var.param`; `:code` `code`; `:emphasis`
  `em`; `:strong` `strong`; `:citation` `cite.citation`; `:input`
  `span.input`; `:format-directive` `code.format-directive` (the tilde
  is added); `:lambda-list-keyword` `code.lambda-list-keyword`;
  `:metavariable` `span.metavariable`, its name in `i` between the
  double angle brackets the sources set.
- **Example notation.**  `span.arrow` with the kind as a second class:
  `→` (`:evaluates-to`), `→` with "or" or "not" in `span.above` (the
  sources set the words over the arrow: `:may-evaluate-to`,
  `:does-not-evaluate-to`), `≡` (`:equivalent`), `▷` (`:output`).
- **References.**  A resolved one is an `a` with its kind as class and
  `href` from `href-to`: `:term-ref` (`term-ref`; `dfn` inside it when
  the use defines the term), `:operator-ref` (`operator-ref
  via-<via>`, the name in `code`), `:section-ref` ("Section 3.4"; the
  chapter's number for a chapter; the id when it has no number),
  `:figure-ref` and `:next-figure` ("Figure 14-1"), `:this-section`
  ("this section").  The words "Section" and "Figure" are the sources'
  (`\secref`, `\figref`).  An unresolved one is a `span` of the same
  classes and `unresolved`, with the id `note-site-problem` gave it
  (`:unresolved-reference`), holding the same text (the label as
  written for a section or figure reference).  An `:operator-ref` the
  model's rule says names no entry (`clref-resolve` gives `:entryless`:
  a keyword, a package, a lambda list or loop keyword) has no target
  by design: a plain `span` of its classes, no defect.
- **Anchors.**  `:index-entry` an empty `a.index-anchor` whose id is
  the node's fragment (`placed-attributes`; a repeat gets `~N`);
  `:issue-start` and `:issue-end` a small `span.issue-marker`
  (`issue-start`, `issue-end`) with `data-issue` and `title` the issue's
  name, `◂` and `▸`.

## Glossary

`src/html/glossary.lisp`; renderers for every node of the glossary area
(`tests/html/unrendered-glossary.sexp` is empty).

- **Group page** (`:glossary-group`, `glossary/<letter>.html`): `h1`, then
  the group's renderer, a `div class="glossary-group"` holding its entries
  (and the anchors between them) rendered in order.
- **Entry**: `article class="glossary-entry"` with `placed-attributes`
  (`g-<site-name of the id>`, `data-src`), an `h2` with the term in a
  `dfn`, a `p class="notation"` (the pronunciation in `span
  class="pronunciation"`, then the entry's parts of speech and usages),
  then its senses.
- **Senses**: numbered ones in an `ol class="senses"` (`li value=N`), a
  sense without a number as a `div class="sense"` of its own (each run of
  consecutive numbered senses is one list); each has a
  `p class="definition"` (its own parts of speech and usages first, then
  the content), a `p class="example"` for each example and its figures.
- **Notation**: parts of speech and usages are `span`s of classes
  `part-of-speech`/`usage` and the value, showing the text the sources set
  (`n.`, `v.t.`, `Trad.` …; `*glossary-part-of-speech-labels*`,
  `*glossary-usage-labels*`, tested against the model's enums).  A `:stress`
  is a `span class="stress <level>"` holding the IPA mark (`ˈ` `ˌ` `ˈˌ`)
  before its syllable.  A `:glossary-example` is a `span
  class="glossary-example"`; the quotes are in its text.
- **`glossary/index.html`** (`:glossary-index`): a letter navigation, then
  for each group a heading linking its page and the list of its terms,
  each linking its entry through `href-to`.

## Math

`src/html/math.lisp`; tests `tests/html/math.lisp`.  MathML Core
(`<math>`, `display="block"` for a display), no script.  Inside a
`<math>` the generic `render` is never called (it writes HTML spans,
invalid there): the math helpers walk the lists themselves
(`math-write-formula` is exported, for a caller that holds a list of math
elements).  The rules, as implemented:

- A character by its class: a blank an `mspace`; a word (an `\hbox`'s
  text, several characters) an `mtext`, its leading and trailing spaces
  made no-break spaces (MathML trims them); classes `:bin`, `:rel`
  (form infix), `:open` (prefix), `:close` (postfix, both with
  `stretchy="false"`: TeX does not stretch them), `:op`, `:punct` `mo`;
  otherwise a digit `mn`, anything else `mi`.  A run of one-digit
  ordinary noads is one `mn`.  The model keeps no font family, so
  `mathvariant="normal"` is never written: a single letter is the
  browser's italic, and a roman letter of the sources cannot be told
  from it.
- A list that is not one element is an `mrow`; an empty group an empty
  `mrow` (the scripts, `mfrac` and `msqrt` need their children).
- Scripts `msub`/`msup`/`msubsup`; above and below
  (`munder`/`mover`/`munderover`) when the noad says `:limits`, or, when
  it says nothing, for an `:op` in a display (TeX's rule); `:no-limits`
  keeps them beside.  Radical (`:delimiter` "√") `msqrt`; accent `mover
  accent="true"`; `:underline` `munder accentunder="true"` with a `_`;
  `:overline` `mover` with U+203E; `:inner` and `:vcenter` `mrow`.
- Fraction `mfrac` (`linethickness="0"` for `:no-rule`; `:thickness`
  converted to `px`, `em`/`ex` kept, an unreadable one the default), its
  delimiters stretchy `mo` in an `mrow` around it; `\left`/`\right`
  stretchy fence `mo` (the null delimiter nothing).
- A style change `mstyle` with `displaystyle` and `scriptlevel`, holding
  the rest of its list; `:math-choice` writes the choice of the style
  in force, tracked in `*math-style*` (a display starts in `:display`,
  scripts and fractions go down as in TeX).
- An inline or a block in a formula (`:code`, `:emphasis`, `:strong`,
  BNF notation, a table in a `\vcenter`) is an `mtext` of its text
  (`plain-text`), with `class` and, for code, emphasis and strong, a
  `mathvariant`; its links and markup are lost, its words are not.
- A display is a `div class="display-math"` (a `span` inside phrasing
  content) holding the `<math>` and, for `:equation-number`, a
  `span class="eqno"` with a `<math>` of its own, before it for
  `:number-left`.  `site.css` styles `.display-math` and `.eqno`.
- A math element met outside a formula is written in a `<math>` of its
  own.  The ratchet of the area is empty: every kind has a renderer.

## Index and style

`src/html/index.lisp`.  The page kinds `:index-index` and
`:index-group`.  An index group page (`index/<letter>.html`, its items the
group's `:index-entry` nodes) shows: the `h1`; a `nav class="index-groups"`
linking every group, the current one `aria-current`; the filter (below);
a `ul class="index-terms"` with one `li class="index-term"` per term.
Terms are the entries' texts compared ignoring case (`index-terms`),
ordered alphabetically, each `li` carrying `data-term` (the text in lower
case).  The term's text is a link (`class="index-text index-kind-<kind>"`, the
entry's `:index-kind`) to the first entry's anchor; every further entry
of the term follows in `span class="index-more"` as a link named by the
title of the page it stands on (entries repeat on a page, their fragments
`idx-…~N`; never a defect).  An entry with no place is shown as text.
`index/index.html` lists the groups (`ul class="index-group-list"`) with
the number of entries of each.  The pages' own words are in
`*index-texts*` (the group labels are navigation labels).  No problem of
the site report comes from these pages.

`src/html/assets/site.css`, copied verbatim, is the site's one stylesheet:
`@font-face` for Inter (UI), Source Serif 4 (prose) and JetBrains Mono
(code, entry names) from `assets/fonts/` (copied by `write-site` from
`vendor/fonts/`, `vendor/PROVENANCE.md`; `font-display: swap`); colours
as custom properties on `:root`, redefined under `prefers-color-scheme:
dark` (unless `data-theme="light"`) and under `data-theme="dark"`;
layouts above; tables, `pre` and display math scroll inside their own
box; no inline style anywhere.  Kind badges are coloured by entry kind,
the signature lines of an entry join into one card, See Also references
are chips.  The code tokens of the highlighter are styled as
`pre.code-block` spans `tok-paren`, `tok-string`, `tok-comment`,
`tok-keyword`, `tok-number`, `tok-quote`, `tok-symbol`, `tok-result` and
`a.tok-std` (a standard symbol linked to its entry).  It styles the
classes the renderers use by meaning, `:target` and the elements
directly.  A class a renderer adds that the sheet does not know is
unstyled, not an error.

`src/html/assets/filter.js`, loaded on every page, does nothing off the
index group pages.  There it shows the filter form (`form.index-filter`,
written `hidden`, so the site works without JavaScript) and hides each
`li.index-term` whose `data-term` does not begin with the typed prefix,
case ignored (a term is matched from its first character, punctuation included); an empty result shows the form's `data-empty` text.

## Documentation pages

(`src/html/markdown.lisp`, `src/html/docs.lisp`; tests
`tests/html/markdown.lisp`, `tests/export/lisp-guide.lisp`.)  The
user-facing documents of the repository are pages of the site, in the
`:doc` layout.  `*guide-pages*` (`pages.lisp`) is the one registry: each
document's key (the page's label), `:path` (`guide/<name>.html`),
`:source` (the repository file), `:title` (its first heading; a test
checks it), `:group` (`:guides` or `:reference`, the sidebar's two
headings) and optionally `:rail-depth`.  Page kind `:guide`: the sidebar lists
the registry by group, the page is the document, the rail lists its
headings of level 2 and 3.  The header's "Guides" link is the first
document's page.  A new document is one line of the registry.

**Links.**  A relative link of a document to another registered document
is a link between their pages (a fragment is kept); any other relative path
is the file's page on GitHub at the build's commit
(`*project-repository*`, `main` when it is unknown) by `docs-resolve-href`;
a link that leaves the repository is a `site-error`, a link to the
repository's root (`.`, `./`, `../..`) is the repository.  Paths in backticks are not
links.  A document names only paths that exist (`docs/process.md`, "Docs
name what exists"; the check reads `docs/guide/*.md` too).

**The Markdown subset.**  `read-markdown` reads: ATX headings (each gets an
id, the heading's words as a slug, `-2` for a repeat), paragraphs (a line
ending in two spaces is a `<br>`), bullet and numbered lists, nested, with
lazy continuation lines (tight lists write no `p`), blockquotes, fenced
code blocks with an info string, pipe tables with alignment, comments
`<!-- -->` (dropped, as in the generated reference's first line); inline code
(with several backticks), `**bold**`, `*em*`, `_em_`, `[text](url)` and
backslash escapes.  A backtick without a partner is text.  Anything else
is a `markdown-error` naming the file and the line, so the documents stay
in the subset: raw HTML (the tags of `*md-html-tags*`, comments of inline
text, autolinks; other `<word>` is text), images, reference links and
their definitions, thematic breaks, setext headings, indented code.
`markdown-emit` writes the AST through the emitter.

**Code blocks.**  A fenced block is `pre.code-block > code.language-<info>`.
The text is written by the function `*markdown-code-renderer*` holds, of
(emitter text language), plain escaped text by default: the highlighter
plugs in there.  In a `lisp-repl` block a line that starts with the prompt
`CL-USER> ` gets the prompt in `span.repl-prompt` and the rest of the line
goes to the renderer as `lisp`; an indented line that follows it (or
another such line) goes on with its form and goes there too; the other lines
are results, plain.

**The guide's examples are tested.**  `check-lisp-guide`
(`tests/export/lisp-guide.lisp`), called by the whole-spec export test with
the directory of the export it has written (so no second whole build),
evaluates the `lisp` blocks of `docs/guide/lisp.md` in a fresh package
(blocks whose info string has `excerpt`, and `sh`, `text`, are skipped),
then each `CL-USER>` line of its `lisp-repl` blocks, with that directory in
place of `#p"build/export/"`, and compares the printed value (`prin1`,
standard syntax, pretty-printed) to the lines that follow.  A change to the
export that changes an answer shown in the guide fails the suite until the
guide is updated.

**data.html.**  Page kind `:data` (path `*data-page-path*`, files under `*site-data-directory*`, built with
`site-data-path`; header link
"Data", the text layout): what is published under `data/`, one section for
the whole export, the sample, the schema and the patches, each with a line
on what it is (`*data-texts*`) and, when `write-site` wrote `data/`, a table
of its files with sizes (the whole export's from its records plus the
manifest, chapters named by number and title).  `write-site` writes `data/`
before the pages and keeps the listing in `site-data-files` (NIL without
`data`; the tables are then left out).

## Sources and defects

(`src/html/sources.lisp`, `src/html/defects.lisp`; tests
`tests/html/sources.lisp`, `tests/html/defects.lisp`.)  Page kinds
`:sources` and `:defects`.

`sources.html`: the upstream repository, directory, commit, date,
archive and notice and the licence of its code (`*provenance*`), then
this repository's `spec/tex/` linked at the build's commit (plain text
when the commit is unknown), then every patch of `(current-patch-set)`
in name order as an `article` `id="patch-NNNN"`: number and name, its
header as the reason, the files it changes, its SHA-256, a link to its
copy `data/patches/<name>` (`sources-patch-path`; `write-site` records each with
`record-file` and copies the files) and its diff in a closed `<details>`,
read from `patches/`.  Labels not in `texts.lisp` are `*sources-labels*`.

`defects.html`: the counts by kind in a table (every kind, zero
included, each linking its section; then the total), then one section per
kind: the kinds of `model:*problem-kinds*` (`id="build-<kind>"`), then
`*site-problem-kinds*` (`id="site-<kind>"`; `:unresolved-reference` is a
kind of both).  Each item: its message, `file:line`, and a link to where
it is rendered: a site problem links to its page and fragment; a build
problem of kind `:unresolved-reference`, `:unresolved-term` or
`:ambiguous-reference` (`*defects-rendered-kinds*`) links to the
site problem at the same span (file and start); one without a node (a TeX
error) shows `file:line` only.  A kind without a problem says "None.".
`defects-groups` gives the groups.  The page reads both reports, so it is
written last; the links it writes are sound only when the pages they name
were written.

## The whole site

`src/html/site.lisp`, `tools/site.lisp`; test
`tests/html/whole-site.lisp`.  `(write-site document build-report
directory &key commit data)` writes the site of the model under
`directory`: it copies `*page-assets*` from `src/html/assets/` and the files of `vendor/fonts/` to `assets/fonts/`, records
as files of the site the data files the pages link (`*site-data-files*`:
`data/export/manifest.json`, `data/sample/manifest.json`,
`data/schema/model.schema.json`, linked by about.html) and the copy of
every patch of `(current-patch-set)` (`data/patches/<name>`), writes every
page of `page-map-pages` in its order (`defects.html` last, so that it
lists what the other pages noted) and, when `data` (the default), writes
`data/`: `data/export/` (the whole export, its `report.json` the defects
in machine form), `data/sample/`, the schema and the patch files,
verbatim.  `commit` defaults to the checkout's `HEAD` (NIL outside one).
It returns the `site`; the caller checks `(link-problems (site-records
site))`.

`make site [OUT=dir]` builds the model once, writes the site to
`build/site/` (it replaces only a directory holding `defects.html` and
`assets/site.css`),
prints the number of pages, the build report and the site report by
kind, then every link problem: those alone fail it (exit status 1).
About 25 s, 859 pages, 11 MB without `data/`.

The suite (`whole-site-pages`) writes every page of the whole model into
a temporary directory, without `data/`, after `forget-job-runs`, and
forgets the runs again at the end.  It checks: the pages are written
within 60 s beyond the model's build (about 1 s now); no link problem;
the site report's counts by kind (`*whole-site-counts*`, a ratchet);
its unresolved references are the build report's problems at a
reference left without a target (`:unresolved-term`,
`:unresolved-reference`, `:ambiguous-reference`), span for span (the
export report's other reference kinds, `:ambiguous-term` and
`:missing-sense`, keep their target); every problem of both reports is
an item of `defects.html`, a build problem rendered unresolved linking
its place.

## Search

`src/html/search.lisp`, `src/html/assets/search.js`; tests
`tests/html/search.lisp` and `whole-site-check-search` of
`tests/html/whole-site.lisp`.

**Data.**  `write-site` writes `search.json` at the site's root (recorded
as a file of the site, `*search-index-path*`) in compact JSON (the JSON
writer's `:compact` option): `{"v": 1, "c": [chapter labels], "r":
[records]}`, a record being `[type, name, tag, chapter, url]`.  `type`:
0 a name of a dictionary entry (`tag` its kind's label), 1 a glossary
term, 2 a section (`name` its title, `tag` its number), 3 an index term.
`chapter` indexes `c` (the number and title of the chapter the node is
in; -1 for none); `url` is relative to the root, with the node's
fragment.  `(search-records site)` gives the same as lists, in document
order, symbols first.  One record per name of an entry (`car` and `cdr`
of one page are two), no two records of one type share a name (case
ignored), and an index term is dropped when a record of another type
bears its name; the rest give the first place the sources index it.

**The palette.**  `search.js` (loaded on every page, deferred) opens a
modal `dialog` on Ctrl/Cmd+K, on `/` outside a field and on a click of
`a.search-open` (without script that link goes to the index page).  It
fetches `search.json` on first use; the root of the site is the parent
of the directory `search.js` is served from, so a site under a
subpath works.  Over `file://` the fetch fails and the palette says
the index needs HTTP.  Ranking: exact name, prefix, prefix of a word (split
at `-`, space, `,`, `*`), substring; ties by type (symbols, glossary,
sections, index terms), then shorter, then alphabetical; at most 50
results, shown under a heading per type; tabs All, Symbols, Glossary,
Sections, Index; up and down move, Enter opens, Esc closes (the dialog
traps focus); results are a `listbox` of `option` links named by
`aria-activedescendant`.  Its styles are the delimited section "Search
palette" of `site.css`.

**Lookup by URL.**  `<page>?q=NAME` on any page looks NAME up (case
ignored): when exactly one symbol bears that name the browser is sent
there (`location.replace`, so Back is not trapped); otherwise the palette
opens with NAME typed.  An editor can use it: in Emacs,
`(browse-url (format "%s/?q=%s" site-root (url-hexify-string name)))`
with `site-root` the site's address, e.g. `https://example.org/spec` .

**Checking the script** is done in a browser, over HTTP (`cd
build/site && python3 -m http.server`): `map` lists mapcar first of its
group, Enter opens `entries/mapc.html`, `/?q=mapcar` redirects to it.

## Deploy

`.github/workflows/pages.yml` builds the site on push to `main`, on pull
requests and by hand: SBCL from apt (as `ci.yml`), the cached `.deps/`,
`make site`, the size and page count in the job summary, the HTML check
(see [Validation](#validation)), then `actions/upload-pages-artifact@v3`
on `build/site`.  Top-level
`permissions: contents: read`.  The deploy job needs the build and runs
only on push to `main` of `can3p/cl-ansi-spec`
(`if: github.repository == 'can3p/cl-ansi-spec'`), with `pages: write`
and `id-token: write`, environment `github-pages` and
`actions/deploy-pages@v4`; its `concurrency` group `pages` never cancels
a running deploy.  The repository's Pages source must be set to
"GitHub Actions", a setting its owner makes.

## Validation

The build job of `pages.yml` checks every page of `build/site/` with the
Nu HTML Checker (`vnu.jar`, the validator project's checker, Java), after
`make site` and before the upload.  It is CI only: no Makefile target and
no part of `make test`; it is the one tool here not written in Lisp.

- **Pin.**  The jar is the `build/dist/vnu.jar` of the npm package
  `vnu-jar` at the exact version `26.11.14` (the checker's build 7a9e046),
  fetched from `https://registry.npmjs.org/vnu-jar/-/vnu-jar-26.11.14.tgz`.
  The tarball must have the SHA-256
  `115cf1f0bd281c931a350b7642ff2614884d35bd2f3e2ce25a6763fea9083b00`,
  checked by `sha256sum --check` before anything is extracted; the jar
  inside has the SHA-256 `7673ca7aa7b0a306cbfabc6d7de3c963df9a289f1809d6b24fbc7d9511bfece5`.
  npm versions cannot be republished, so the pin does not move under the
  job.  The validator project's GitHub `latest` release was not used: it is
  a moving tag, and the dated release tags carry no `vnu.jar` asset.  To
  move the pin, pick a newer `vnu-jar` version at least two weeks old, take
  its tarball's SHA-256, and change `VNU_TARBALL`, `VNU_TARBALL_SHA256`, the
  version named in the summary step and this section together.
- **Checks.**  Every `*.html` under `build/site/` (`--skip-non-html` skips
  the rest: `data/` holds the exports, JSON and S-expressions, which are
  not HTML), with `--errors-only --format gnu`: errors only, no warnings.
  Its messages go to the job log (the first 200 lines); the error count
  goes to the job summary with the page count.
- **Fails the job.**  Any error line, or a non-zero exit of the checker,
  fails the build job, so the deploy job never runs and nothing is
  uploaded.  This is the "malformed page" invariant of [Rules](#rules),
  checked by an external parser.  A broken link still fails
  `make site` itself, and a model defect is still only listed on
  `defects.html`.
- **Not checked here.**  The checker's warnings, the stylesheet and the
  script (not HTML).  Pages are checked where `upload-pages-artifact`
  uploads them, `build/site/`.
