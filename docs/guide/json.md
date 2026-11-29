# The JSON export

The whole model of the standard is published as JSON files, validated against
a JSON Schema, with no program needed to read them. Every file also exists as
S-expressions with the same content, for Lisp: see
[Use it from Common Lisp](lisp.md). This page describes the JSON and what it is
good for; [Consuming the exports](../consuming.md) is the reference for
reading it, and the [model reference](../model-reference.md) lists every node
kind.

## What is in it

The files are listed on the Data page, under `data/export/`:

- `chapters/<id>.json`, one file per chapter, front matter included;
- `glossary.json` and `index.json`;
- `report.json`, what the build could not resolve;
- `manifest.json`, which lists every other file with its SHA-256, the schema's
  version and the patches the sources were built with.

A small sample, `data/sample/`, holds six dictionary entries: enough to build a
reader against without downloading the whole standard.

## The shape

- Every node is an object with a `kind` and a `span`, the place of its TeX in
  the sources, as a file, character offsets, a line and a column. The other
  fields depend on the kind.
- Text is an object too, `{"kind": "text", "text": "…"}`, so that an array of
  nodes never mixes strings with objects and typed languages can decode it
  directly.
- A reference carries its `target`, the pair of a kind and an id, such as a
  glossary term or an entry. A reference the build could not resolve has a
  `target` of `null` and is listed in `report.json`.
- Ids come from the sources, never from numbering: a dictionary entry's id is
  derived from its first name (made unique where two entries share one), a
  chapter's is its TeX label.
- A field without a value is omitted, never `null` or an empty array, except
  `target`.

For example, this is how the entry for `endp` starts (`data/sample/entries/endp.json`,
shortened), and one of the references in its Arguments and Values part:

```json
{
  "schemaVersion": "…",
  "entry": {
    "kind": "dictionary-entry",
    "span": {
      "file": "dict-conses.tex",
      "start": 46461,
      "end": 48187,
      "line": 1702,
      "column": 0
    },
    "id": "endp",
    "names": [
      "endp"
    ],
    "entry-kind": "function",
    "parts": [ … ]
  }
}
```

```json
{
  "kind": "term-ref",
  "span": {
    "file": "dict-conses.tex",
    "start": 46611,
    "end": 46621,
    "line": 1710,
    "column": 17
  },
  "text": "list",
  "target": {
    "kind": "glossary",
    "id": "list"
  }
}
```

## The schema

`data/schema/model.schema.json` is a JSON Schema (draft 2020-12) generated from the
same declarations that define the model, one definition per node kind. A file
of the export validates against it node by node, and the manifest's
`schemaVersion` is its digest, so a reader can refuse a file written with
another schema.

## What to do with it

- **Editor help.** Index the dictionary entries by name and answer a
  "describe this symbol" request from the file, offline, as an editor plugin or
  a language server would.
- **Other languages.** There are no bindings to keep in step: generate types
  for your language from the schema with a standard code generator, and decode
  the files into them.
- **Search.** Feed the chapters, the glossary and the index to a search
  engine, with each node's `span` to link a hit back to its place in the
  sources.
- **Diffing revisions.** The files are written in a fixed byte format, one
  member per line, so two exports of two revisions of the draft or of two sets
  of patches compare with an ordinary diff.
- **Linters and checkers.** Lambda lists, entry kinds and cross references are
  data: check code or documentation against the standard instead of its prose.

Before trusting a file, compare its SHA-256 with the manifest's.
