# zColly-LF

> **Z-series open-source navigation**: this project is part of the Z-series open-source ecosystem. Project entry [zpascal.net](https://zpascal.net) · Capability and download overview [zpascal.net](https://zpascal.net/) · Desktop workbench [Z-Studio](https://zpascal.net/zstudio.html) · GitHub [@PassByYou888](https://github.com/PassByYou888) · Feedback [Issues](https://github.com/PassByYou888/zColly-LF/issues)

> Chinese version: [README.md](README.md) | English version: [README_en.md](README_en.md)

A general-purpose Go crawler powered by **gocolly/colly v2.3.0**, exposed to **Pascal** (and future languages) through **LingoFuse**. The service speaks a language-neutral JSON v1 envelope (App `Colly`, endpoint `ipc:colly`); Pascal is the first client, with 30+ other language bindings planned on the same protocol.

## What it does

- **Single-page fetch** — `colly.fetch`: title, text, status, links and response summary; `save_blob=true` writes the result to a spool file for zero-copy mapping.
- **Structured extraction** — `colly.extract`: CSS selector rules (`row_selector` + up to 30 fields, with `attr` and `all`) returning structured rows.
- **Site crawling** — `colly.crawl`: real colly Collector/OnHTML/OnResponse/OnError/LimitRule/Async with depth, page, delay and parallelism limits.
- **Link analysis** — `colly.links`: deduplicated link set with internal/external counts.
- **Batch audit** — `colly.audit`: HTTP status, title, meta, canonical, Open Graph, H1, image alt, external links and word count for up to 20 URLs.
- **robots compliance** — `colly.robots`: parse `robots.txt` and judge test URLs; missing robots.txt allows all.
- **Sitemap builder** — `colly.sitemap`: crawl pages and emit standard `<urlset>` XML.
- **Contacts and assets** — `colly.contacts`: emails, social links, external domains, document/archive assets and external links.
- **Zero-copy results** — `save_blob=true` writes summaries to spool files; the Pascal client maps them read-only with `CreateFileMapping + MapViewOfFile`.
- **Pascal client** — seven units under `clients\pascal\`, compatible with FPC 3.2.2 / Lazarus and Delphi 37 Win64, with automatic service start.

## Quick start

1. Install Go 1.25+ and build the colly worker (`github.com/gocolly/colly/v2 v2.3.0` is pinned by `go.mod`/`go.sum`):

```powershell
Push-Location src\go\collyworker
go build -o ..\..\..\deploy\collyworker.exe .
Pop-Location
```

2. Put local LingoFuse runtime DLLs into `deploy\` (not committed), and optionally override worker path or spool directory in `config\service.local.json` (not committed).

3. Start the service from the repository root:

```powershell
python -X utf8 colly_lf_service.py
python -X utf8 colly_lf_service.py --info
```

4. Run the LingoFuse end-to-end smoke test (service must be running):

```powershell
python -X utf8 tests\lf_client_smoke.py ipc:colly
```

Expected: `LF_SMOKE_OK 19/19`.

5. Build and run the Pascal demos (sources in `demos\pascal\`):

```powershell
$env:Z_CORE_DIR = '<zcore-dir>'
powershell -File demos\pascal\build_demo.ps1
demos\pascal\Binary\_1528_zColly_AllInOne.exe --json=result.json --log=run.log
demos\pascal\Binary\_1529_zColly_SiteMapper.exe --auto --base=<repo-dir>
```

## Service API summary

Requests are LingoFuse calls with `app=Colly`, APIs such as `colly.fetch`, and JSON object parameters. Success responses are `{ "ok": true, "v": 1, "api": "...", "data": {...}, "meta": {...} }`; failures are `{ "ok": false, "v": 1, "error": {"code":"...","message":"...","detail":"..."} }`.

- `colly.info` / `colly.health` / `colly.ping`
- `colly.fetch`, `colly.extract`, `colly.crawl`, `colly.links`
- `colly.audit`, `colly.robots`, `colly.sitemap`, `colly.contacts`
- `colly.bye`, `colly.shutdown`

Error codes: `BAD_REQUEST`, `INVALID_URL`, `INVALID_RULE`, `BACKEND_UNAVAILABLE`, `JOB_TIMEOUT`, `JOB_FAILED`, `TOO_MANY_URLS`, `BUSY`, `INTERNAL`. See `docs\API.md` for every field.

## Repository layout

- `colly_lf_service.py` — LingoFuse service entry (App `Colly`).
- `src\collylf\` — `config.py`, `proto.py`, `rules.py`, `engine.py`, `lfbridge.py`.
- `src\go\collyworker\` — Go colly worker (`main.go`, `go.mod`, `go.sum`).
- `clients\pascal\` — `Colly.Types`, `Colly.Json`, `Colly.Protocol`, `Colly.Client`, `Colly.Blob`, `Colly.Service.Manager`, `Colly.Facade` plus `lf\` bindings.
- `demos\pascal\` — one CLI workbench (1528), fourteen real-world Lazarus/FPC demos (1529–1539, 1589–1591), one Delphi compatibility demo (1540), shared demo kit, real screenshots and docs.
- `docs\` — `API.md`, `PASCAL_CLIENT.md`, `BUILD_AND_RUN.md`, `ECOSYSTEM.md`.
- `tests\lf_client_smoke.py` — 19-check LingoFuse end-to-end smoke.

## Dependencies

- Go: `github.com/gocolly/colly/v2 v2.3.0` (Apache-2.0) and its module dependencies; no model weights, no GPU.
- Python: system Python plus local `lingofuse` package (MIT, not bundled); no extra pip packages.
- LingoFuse: native runtime DLLs in local `deploy\` (not committed); unmodified Pascal bindings in `clients\pascal\lf\`.
- Pascal toolchain: FPC 3.2.2 + Lazarus LCL (1529–1539), Delphi 37 Win64 (optional, 1540), local Z core units (not redistributed).
- Reference projects: zTrafilatura-LF, zYtDlp-LF, zScrapling-LF, zCrawl-LF; upstream gocolly/colly (https://github.com/gocolly/colly).

## Demos and real screenshots

Thirteen demos in total: one CLI workbench, eleven real-world Lazarus/FPC GUI applications, and one Delphi compatibility demo. All run against real gocolly/colly v2.3.0 and public sandbox sites; every GUI log ends with `DEMO_OK`.

- **1528 zColly AllInOne** — CLI covering all eight modes plus error checks, 13/13 live checks.
- **1529 zColly SiteMapper** — site mapping: 8 pages, 140 links, exports `site_map.csv`.
- **1530 zColly CatalogCollector** — extracts 20 books with title/price/stock/link to `catalog_books.csv`.
- **1531 zColly PriceMonitor** — threshold £30: 7 below, 13 above, cheapest £13.99, exports `price_alerts.csv`.
- **1532 zColly QuoteExtractor** — extracts 10 quotes with author and tags to `quotes.csv`.
- **1533 zColly PaginationHarvester** — harvests 3 pages / 30 quotes / 20 authors across `/page/N/`.
- **1534 zColly LinkAuditor** — audits 3 URLs: 2 OK, 1 broken (HTTP 404), exports `link_audit.csv`.
- **1535 zColly SeoInspector** — SEO audit: HTTP 200, 308 words, 20 images, 0 missing alt.
- **1536 zColly RobotsChecker** — python.org robots.txt: 2 rules, 2 allowed, 2 blocked.
- **1537 zColly SitemapBuilder** — generates a 4-URL, 367-byte `sitemap_generated.xml`.
- **1538 zColly ContactExtractor** — scans 4 pages: 6 social links, 55 external domains.
- **1539 zColly PoliteBench** — fast 5047 ms vs polite 36610 ms on the same 3-page crawl.
- **1540 zColly DelphiCompat** — Delphi 37 Win64 console demo, 10/10 checks, `DELPHI_COMPAT_OK`.

Screenshots are under `demos/pascal/screenshots/`. See `README.md` for the illustrated Chinese version.

## Author

**Lao Zhang** — independent developer, z-series open-source tools.
