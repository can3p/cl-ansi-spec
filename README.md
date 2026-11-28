# TODO: write an ansi spec parser and renderer for Common Lisp ANSI Spec

Check the spec source in https://github.com/LispLang/ansi-spec

The first task is to write a reproducible parser for common lisp spec
that would produce an AST that can be used for the spec analysis
and subsequent processing.

The second task is to write an example renderer that would produce
a nice looking html website with the spec and publish it on github
pages for this repository.

The site is published at https://can3p.github.io/cl-ansi-spec/ by
`.github/workflows/pages.yml`, on every push to `main`.
