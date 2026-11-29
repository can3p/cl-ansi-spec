# What this site is

This site is the draft ANSI Common Lisp standard (dpANS3) read from its
original TeX sources into a semantic model, and published two ways: as pages
to read and as data to load into your own tools. Nothing here is typeset from
the TeX. A parser reads the sources, builds a typed tree of the standard's
parts, and the pages and the data files are both written from that tree.

## What the model holds

The standard is a tree. A document holds chapters, chapters hold sections,
and a section of a dictionary chapter holds its entries: one per operator,
variable, type or condition, with its syntax, arguments, description,
examples, see-also references and notes as separate parts. Beside the tree
stand the glossary's entries and the index's entries. A reference in the text
(to a glossary term, an entry, a section or a figure) is a link to the node it
names, not a string. The [model reference](../model-reference.md) lists every
node kind and field.

## How the pages are organised

- **Standard** is the draft in its own order: the contents, then a page per
  chapter, per top-level section and per dictionary entry. A sidebar lists the
  chapter, and each page has previous and next links.
- **Glossary** and **Index** are the standard's own: the glossary by letter,
  the index by the letters its entries begin with.
- **Guides** (these pages) explain the site and how to use the data.
- **Data** lists the files published beside the pages.
- **Sources** says which files the pages were built from and which patches were
  applied to them. **Defects** and **About** are described below.

Any page accepts `?q=<name>` and jumps to the entry of that name.

## Defects are published

The sources are not perfect, and the parser does not hide it. A reference it
cannot resolve, a TeX error it had to recover from and a construct without a
renderer are all shown on the page where they stand, and every one is listed on
the Defects page. The counts are pinned by the project's tests, so the list can
only shrink as fixes land.

## Patches

The pristine TeX sources are never edited. Corrections to them are kept as
independent, numbered patches in `patches/`, applied on top of `spec/tex/`
before the model is built. Each patch is a unified diff you can read on the
Sources page and download from the Data page. The manifest of every export
names the patches it was built with.

## Where to start

- To read the standard, open **Standard** and choose a chapter, or search for a
  symbol.
- To use the data from Common Lisp, follow
  [Use it from Common Lisp](lisp.md): a lookup for the standard's symbols in
  about thirty lines.
- To use it from another language, or to understand the file format, read
  [The JSON export](json.md), then
  [Consuming the exports](../consuming.md).
- To see how the project is built, start with `docs/architecture.md` in the
  [repository](https://github.com/can3p/cl-ansi-spec).
