# Third-Party Notices

Original code and documentation in zColly-LF (`colly_lf_service.py`, `src/collylf/`, `src/go/collyworker/`, `clients/pascal/Colly.*.pas`, `demos/pascal/`, `scripts/`, `docs/`, `tests/`) are released under Apache-2.0; see `LICENSE`. The LingoFuse service/client skeleton follows the conventions of the author's earlier z-series projects; the Pascal client and demos were adapted for gocolly/colly.

## 1. Third-party source included in the repository

- **LingoFuse Pascal bindings `clients/pascal/lf/lingofuse_import.pas` and `clients/pascal/lf/lingofuse_helper.pas`** (also copied to `demos/pascal/Common/lf/`): from the LingoFuse project, MIT license, Copyright (c) 2026 Lao Zhang. Unmodified; full license text in `LICENSES/lingofuse-MIT.txt`.
- **Demo code under `demos/pascal/`** is original work for this project.
- `src/go/collyworker/go.mod` and `go.sum` reference `github.com/gocolly/colly/v2 v2.3.0` and its transitive Go modules; those modules are downloaded by Go tooling and are not vendored here.

## 2. Runtime dependency: gocolly/colly (not bundled)

- **gocolly/colly v2.3.0** — Apache-2.0, https://github.com/gocolly/colly. Installed via Go modules when building `collyworker.exe`; standard license text in `LICENSES/colly-Apache-2.0.txt`.
- colly's transitive Go module dependencies are fetched from the Go module proxy and are not bundled here.
- The compiled `collyworker.exe` is a local build artifact under `deploy\` or `bin\` and is not committed to Git.

## 3. Binaries and runtime not distributed in the repository

- **LingoFuse native runtime**: `LingoFuse64.dll`, `z_ipc_64.dll`, `mimalloc64.dll`, `mimalloc-redirect.dll`. They are copied from a local LingoFuse distribution into `deploy\`; they are not committed to Git. LingoFuse is MIT; mimalloc is MIT (https://github.com/microsoft/mimalloc).
- **LingoFuse Python binding**: the `lingofuse` package is imported from the local LingoFuse Python installation and is not bundled in this repository.
- **Pascal toolchain**: Lazarus and Free Pascal Compiler (GPL/LGPL with linking exception) and Delphi are not distributed here. Z core library units referenced through compiler configuration are not redistributed here either.

## 4. Test data

- Smoke tests and demos access public sandbox sites including `https://books.toscrape.com/`, `https://quotes.toscrape.com/` and `https://www.python.org/`. Screenshots show small rendered excerpts and summaries produced by the demo applications; no scraped page corpus is redistributed in this repository.