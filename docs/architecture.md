# Architecture

## End goal

A **semantic model of the ANSI Common Lisp standard**, parsed completely and
reproducibly from the dpANS3 TeX sources in `spec/tex/` (plus our patches in
`patches/`). The model is the product. It holds:

- chapters, sections and subsections, with numbers and labels;
- glossary entries;
- dictionary entries: names, kind (Function, Macro, …) and their labelled
  parts (Syntax, Arguments and Values, Description, Examples, See Also, …);
- figures and tables, syntax and BNF, issue references, editor notes;
- the **cross-reference graph**: term → glossary entry, operator → dictionary
  entry, section/figure reference → section/figure;
- inline content by *meaning* (term, parameter, code, emphasis, math), never
  by font;
- the source span every node came from.

It is exported in stable, documented formats (S-expressions and JSON). It can
drive our own HyperSpec-like site or any other analysis. The HTML site is one
consumer; nothing is shaped around it. Nothing is ever taken from the Common
Lisp HyperSpec (see `AGENTS.md`).

## Principles

1. **Exact where meaning is decided.** The sources rely on TeX itself:
   catcode changes, `\obeylines` code blocks, `\def`s inside chapters, and
   counters that number sections. So reading, expansion, assignments and
   conditionals follow TeX's rules exactly.
2. **No typesetting.** Font metrics, line breaking, page breaking and box
   dimensions are not emulated. Layout primitives are parsed, so that the
   input stays in sync, and are then kept as presentational hints or dropped.
   [TeX fidelity](tex-fidelity.md) lists what is exact and what is not.
3. **Meaning is observed, not reconstructed.** The spec's meaningful macros
   (`\term`, `\begincom`, `\label`, …) form a declared
   [semantic vocabulary](vocabulary.md). The expander reports where each one
   begins and ends instead of guessing structure from layout afterwards.
4. **Everything points back to its source.** Every token, event and model
   node carries a span (file, offsets, line, column).
5. **Modular, one-way layers.** Each phase is its own package with a small
   exported interface. It depends only on the phases before it, and it is
   testable alone.

## Phases

```
spec/tex/ + patches/ ──► 0 Sources ──► 1 Reader ──► 2 Expander ──► 3 Semantic layer
                                                                       │ event stream
                                       5 Consumers ◄── 4 Model builder ◄┘
                                       (exports, HTML)   (document model)
```

| # | Phase | Input → output | Package | Milestone |
|---|-------|----------------|-------------------|-----------|
| 0 | Sources | files → named line sources; patched tree | `cl-ansi-spec` (source), `cl-ansi-spec/patch` | M0 ✅, M4 |
| 1 | Reader | characters → tokens with spans, under the *current* catcodes | `cl-ansi-spec/tex` | M1 ✅ |
| 2 | Expander | tokens → executed TeX: macros, conditionals, assignments, registers | `cl-ansi-spec/expand` | M2 ✅ |
| 3 | Semantic layer | expander activity → **event stream** | `cl-ansi-spec/semantic` | M2 ✅ |
| 4 | Model builder | event streams of all chapters → **document model**, resolved references | `cl-ansi-spec/model` | M3 ✅ |
| 5 | Consumers | model → S-expression/JSON exports, HTML site | `cl-ansi-spec/export`, `cl-ansi-spec/html` | M3 ✅, M5 ✅, M6 ✅ |

Development aids are packages outside the phases, depending on them
one way like a phase: `cl-ansi-spec/inventory` (`src/inventory/`) surveys
the sources' macros with the reader alone, for `make vocab`
([vocabulary](vocabulary.md), "Choosing entries").

- **Sources.** These are the pristine tree and the plain-TeX files vendored
  under `vendor/plain/` (`vendor/PROVENANCE.md`). An `\input` name is looked
  up along a search path, the spec tree first (`find-input-file` in
  `src/source.lisp`); a name found in both trees is an error, so each source
  keeps its own file name in spans. File access goes through a pluggable
  *resolver*, which by default follows that search path.
  The **patched tree** lives in memory: the patch files of `patches/` are loaded
  and checked (`load-patch-set`, `src/patch/set.lisp`: names, headers,
  independence), applied to the pristine text, and a file of the spec
  tree is read as its patched text under its own name, so spans point
  into the patched text.  The hook is `*source-overlay*` in
  `src/source.lisp`, consulted by `open-line-source` for the spec tree
  only (never `vendor/`), which the patch package installs; `make patched`
  writes the tree to `build/patched/` for reading and diffing.
  `applied-patches` gives each patch's name and SHA-256.
  Missing generated files (`chap-N.fig`, `.tc`, `.toc`, `.idx`) are
  synthesised by the resolver, not treated as errors.
- **Reader** ([reader](reader.md)). This is a lazy, pull-based token stream. It consults the
  catcodes and `\endlinechar` at every token, because the sources change them
  while being read. TeX's single input stack (files, token lists, backed-up
  tokens) lives here.
- **Expander.** It runs TeX's semantics below typesetting. Each chapter is
  its own TeX job. Every job starts from a snapshot of the state after
  `plain.tex` has been loaded.
- **Semantic layer.** It turns vocabulary hits, text, and the remaining
  presentational primitives into a flat [event stream](events.md).
- **Model builder.** It assembles the events into the
  [document model](model.md) and resolves every reference. Anything
  unresolved is reported, never silently dropped.
- **HTML site** ([site](site.md)). It writes the model as a static site
  through its own emitter, page by page, every defect shown where it
  stands and listed; Lisp code highlighted at build time, the user guides
  (`docs/guide/`) rendered as pages, a symbol search over an index written
  at build time.

## Example, end to end

Source (`dict-conses.tex:1702`, abridged):

```tex
\begincom{endp}\ftype{Function}
\label Syntax::
\DefunWithValues endp {list} {generalized-boolean}
\label Arguments and Values::
\param{list}---a \term{list},
\issue{DOTTED-LIST-ARGUMENTS:CLARIFY}
 which might be a \term{dotted list} or a \term{circular list}.
\endissue{DOTTED-LIST-ARGUMENTS:CLARIFY}
...
\label Side Effects:\None.
...
\endcom
```

Event stream, as phase 3 emits it (spans and fonts omitted; each
argument, a token list, shown as its tokens' text, as `make events`
shows them; the paragraphs, `(:text …)`
and `(:space)` events of the typeset text abridged):

```lisp
(:begin :com :arguments ("endp" "Function"))
(:mark :index-ref :arguments ("endp"))
(:mark :label :arguments ("Syntax" ":"))
(:begin :paragraph)
(:begin :defun :arguments ("endp" "list" "generalized-boolean"))
(:text "endp") (:space) (:text "list")
(:begin :evaluates-to :arguments ()) … (:end :evaluates-to)
(:space) (:text "generalized") (:text "-") (:text "boolean")
(:end :defun)
(:end :paragraph)
(:mark :label :arguments ("Arguments and Values" ":"))
(:begin :paragraph)
(:begin :param :arguments ("list")) (:text "list") (:end :param)
(:text "-") (:text "-") (:text "-") (:text "a") (:space)
(:begin :term :arguments ("list")) (:text "list") (:end :term) (:text ",") (:space)
(:begin :issue :arguments ("DOTTED-LIST-ARGUMENTS:CLARIFY"))
(:text "which") … (:begin :term :arguments ("dotted list")) … (:end :term) …
(:end :issue :arguments ("DOTTED-LIST-ARGUMENTS:CLARIFY"))
…
(:mark :label :arguments ("Side Effects" "\\None "))
(:mark :label-confidence :arguments ("."))
…
(:end :com :arguments ())
```

Document model, as phase 4 builds it (spans and most content omitted):

```lisp
(:dictionary-entry
 :id "endp" :names ("endp") :entry-kind :function
 :span ("dict-conses.tex" :line 1702)
 :parts
 ((:part :title "Syntax"
   :content ((:operator-signature :operator :function :names ("endp")
              :lambda-list ((:param :name "list"))
              :values ((:param :name "generalized-boolean")))))
  (:part :title "Arguments and Values"
   :content ((:paragraph
              (:param :name "list") "—a " (:term-ref :text "list" :target (:glossary "list")) ","
              (:issue-start :name "DOTTED-LIST-ARGUMENTS:CLARIFY")
              " which might be a "
              (:term-ref :text "dotted list" :target (:glossary "dotted list")) " or a "
              (:term-ref :text "circular list" :target (:glossary "circular list")) "."
              (:issue-end :name "DOTTED-LIST-ARGUMENTS:CLARIFY"))))
  (:part :title "Side Effects" :none t)
  (:part :title "Notes"
   :content ((:paragraph "The purpose of "
              (:operator-ref :text "endp" :via :function :target (:entry "endp")) " is to test ...")))))
```

[Document model](model.md) has the schema draft; [exports](exports.md)
has the export formats, their JSON Schema and versioning.

## Code layout and composability

- One package per phase. A phase uses only the *exported* symbols of the
  phases below it, and nothing reaches back up. Packages use
  `:import-from`, not `:use`, across phase boundaries.
- Within a phase, files are small and each has one job. The dependency order
  is the `:serial` order in `cl-ansi-spec.asd`, and each file starts with a
  header that says what it holds.
- State is passed explicitly (`tex-state`, `input-stack`, …). Special
  variables are allowed only for dynamic context that TeX itself scopes, and
  each one is documented where it is defined.
- Extension points are data or protocols, not edits scattered across the
  code: the file resolver, the primitive table, the vocabulary table, and the
  export writers.
- Each package has its own test suite under `tests/<phase>/`, and its own
  debugging tool under `tools/`: `make tokens`, and as their phases land
  `make vocab`, `make expand`, `make events`
  and `make model`.

## Status

| Phase | State |
|-------|-------|
| 0 Sources | pristine and vendored trees, search path and resolver done; unified diffs are read and applied strictly (`src/patch/`); the patch set (`src/patch/set.lisp`) is checked and every job reads the patched tree (M4) |
| 1 Reader | done (M1) |
| 2–3 Expander, semantic layer | done (M2): TeX below typesetting (`src/expand/`, `make expand`), plain TeX's format, the vocabulary and its observation (`src/semantic/`, `make events`); every chapter job runs and its events are checked (`tests/semantic/spec-jobs.lisp`, `make snapshots`) |
| 4–5 Model, exports | done (M3): the builders of every area (`src/model/`), ids and resolved references, the build report; the whole spec builds, its report pinned and each job's model kept as a snapshot (`tests/model/whole-spec.lisp`, `tests/model-snapshots.sexp`); the JSON Schema and the reference doc generated from the declarations (`make generate`); the exports and the sample export (`make export`, `make sample`), valid against the schema, checked by an external validator in CI ([consuming](consuming.md)) |
| 5 HTML site | done (M5): the package (`src/html/`, [site](site.md)): the emitter and its link records, site names and the page map, the renderer table (every node kind rendered), the site report, the page shell, the pages of every area, sources.html and defects.html; the whole site written by `make site` (`write-site`), every link checked and the site report pinned by the suite (`tests/html/whole-site.lisp`); deployed to GitHub Pages by `.github/workflows/pages.yml` after the Nu HTML Checker passes on every page ([site](site.md), "Deploy"); redesigned (M6 ✅): self-hosted fonts, sidebar and rail layouts, build-time highlighting, the guides and data.html, symbol search with `?q=` lookup |

Related: [process](process.md) explains how work advances.
[History](history/) records finished milestones.
