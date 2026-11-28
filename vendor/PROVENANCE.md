# Provenance of `vendor/plain/`

Every TeX job starts from the state after Knuth's plain TeX format has been
run through our expander (`docs/tex-fidelity.md`, "Jobs"). The two files of
that format are copied **verbatim** from

- package:  `texlive-base`, version `2023.20240207-1` (Debian's packaging,
  as shipped by Ubuntu 24.04 "noble")
- archive:  `http://archive.ubuntu.com/ubuntu/pool/universe/t/texlive-base/texlive-base_2023.20240207-1_all.deb`
- `.deb` SHA-256: `d5fb8e71ede65344896349498fc9d8931dfdc69892c601f0c406c2767ccd6216`

| File | Path in the package | Notes |
|------|---------------------|-------|
| `plain.tex` | `usr/share/texlive/texmf-dist/tex/plain/base/plain.tex` | `\fmtversion` 3.1415926535 |
| `hyphen.tex` | `usr/share/texlive/texmf-dist/tex/generic/hyphen/hyphen.tex` | Knuth's hyphenation patterns |

To reproduce: `apt-get download texlive-base=2023.20240207-1`, then
`dpkg-deb -x` the package and compare with `vendor/SHA256SUMS`.

## Licence

Both files permit unlimited copying and redistribution **as long as they
are not modified**; a modified file must not keep its name (see the header
of each file). Hence:

- **Never edit files under `vendor/plain/`.** `patches/` applies only to
  `spec/tex/`, never here.
- `vendor/SHA256SUMS` records the pristine contents. Verify with:

  ```sh
  (cd vendor/plain && sha256sum -c ../SHA256SUMS)
  ```

## Known facts about the files

- Pure ASCII, LF line endings.
- A closed set: `\input hyphen` is the only `\input` in `plain.tex`, and
  `hyphen.tex` inputs nothing.
- `plain.tex` ends by defining `\fmtname`; it has no `\dump` (INITEX users
  add one). Our snapshot of the state replaces it.
- `plain.tex` loads fonts (`\font\tenrm=cmr10`, ...). No font metric
  files are vendored: fonts are identifiers without metrics
  (`docs/tex-fidelity.md`, "Not emulated").

# Provenance of `vendor/fonts/`

The fonts of the site (`docs/site.md`, "Index and style") are copied
**unmodified** from their upstream releases, each with its licence file
(all three under the SIL Open Font License 1.1, which allows
redistribution with the licence and the copyright notice, and forbids
selling the fonts alone).  The site copies them to `assets/fonts/`; the
stylesheet declares them with `font-display: swap`.

| Files in `vendor/fonts/` | Upstream archive (SHA-256 of the archive) | Path in the archive |
|--------------------------|-------------------------------------------|---------------------|
| `InterVariable.woff2`, `InterVariable-Italic.woff2`, `Inter-LICENSE.txt` | Inter 4.1, `https://github.com/rsms/inter/releases/download/v4.1/Inter-4.1.zip` (`9883fdd4a49d4fb66bd8177ba6625ef9a64aa45899767dde3d36aa425756b11e`) | `web/`, `LICENSE.txt` |
| `JetBrainsMono-Regular.woff2`, `-Medium`, `-SemiBold`, `-Italic`, `JetBrainsMono-OFL.txt` | JetBrains Mono 2.304, `https://github.com/JetBrains/JetBrainsMono/releases/download/v2.304/JetBrainsMono-2.304.zip` (`6f6376c6ed2960ea8a963cd7387ec9d76e3f629125bc33d1fdcd7eb7012f7bbf`) | `fonts/webfonts/`, `OFL.txt` |
| `SourceSerif4Variable-Roman.ttf.woff`, `SourceSerif4Variable-Italic.ttf.woff`, `SourceSerif4-LICENSE.md` | Source Serif 4.005R, `https://github.com/adobe-fonts/source-serif/releases/download/4.005R/source-serif-4.005_Desktop.zip` (`549fdb8f9a682bd06944298621404969f6de77c2e422ff3b8244a1dcd6a0c425`) | `source-serif-4.005_Desktop/VAR/WOFF/TTF/`, `source-serif-4.005_Desktop/LICENSE.md` |

Notes: JetBrains Mono ships no variable WOFF2, so four static weights are
used (regular, medium, semibold, italic).  The WOFF2 folders of the
Source Serif release are empty, so its variable fonts are the WOFF
(version 1) files, which every browser reads.

`vendor/fonts.SHA256SUMS` records the pristine contents.  Never edit a
file under `vendor/fonts/`.  Verify with:

```sh
(cd vendor/fonts && sha256sum -c ../fonts.SHA256SUMS)
```
