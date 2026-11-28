# ANSI spec parser and renderer for Common Lisp ANSI Spec

Check the spec source in https://github.com/LispLang/ansi-spec

The project provides a parser for Common Lisp ANSI Spec Draft 3 that
allows anyone to analyse or process the spec as they please without
processing the tex files + html renderer that produces the readable
result.

The original tex files are untouched, however there is a number of
patches for the spec in places where the assumption was that the
text needed a fix.

There are some [unresolved](https://can3p.github.io/cl-ansi-spec/defects.html)
issues, the numbers will go down with time.

Disclaimer: the project was done from start to finish by Claude
with some initial steering. You can look a the code if you like,
but do not ask me about code style or patterns used.

Pull requests are not accepted, but feel free to open an issue if
needed.

The site is published at https://can3p.github.io/cl-ansi-spec/ by
`.github/workflows/pages.yml`, on every push to `main`.

Please check it or the [docs](docs/) folder for more information.

License: GPL3
