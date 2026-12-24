# Ecosystem Notes

zColly-LF is the fifth entry in the author's z-series of crawler / extraction bridges. The goal is consistent: wrap a best-in-class crawler behind a language-neutral LingoFuse JSON v1 service, then ship a first-class Pascal client and a broad demo matrix, so future language bindings (30+ planned) only need to speak the same protocol.

## Position in the z-series

| Project | Upstream | Focus | Endpoint |
| --- | --- | --- | --- |
| zCrawl-LF | crawl4ai | browser crawling | `ipc:zcrawl` |
| zScrapling-LF | Scrapling | adaptive scraping | `ipc:scrapling` |
| zTrafilatura-LF | trafilatura 2.4.0 | article text | `ipc:trafilatura` |
| zYtDlp-LF | yt-dlp 2026.12.12 | video/audio media | `ipc:ytdlp` |
| **zColly-LF** | **gocolly/colly v2.3.0** | **general-purpose Go crawler** | **`ipc:colly`** |

## Upstream

- gocolly/colly (Apache-2.0, https://github.com/gocolly/colly) is a widely used Go scraping/crawling framework with about 25k GitHub stars. Version tested here: v2.3.0.
- The wrapper compiles a standalone Go worker (`collyworker.exe`) that owns all colly Collector, OnHTML, OnResponse, OnError, LimitRule and Async usage; the Python LingoFuse service only validates rules and manages job isolation, timeouts and spool blobs.

## Design choices

- **Language-neutral protocol first**: eight modes (`fetch`, `crawl`, `extract`, `links`, `audit`, `robots`, `sitemap`, `contacts`) share one JSON envelope, so future bindings do not depend on Go or Python internals.
- **One process per job**: the Python service starts one worker per request, isolating panics/timeouts and keeping concurrency controlled by a semaphore (default 3 jobs).
- **Zero-copy summaries**: `save_blob=true` writes result data to spool files for read-only mapping with `TCollyBlobView`.
- **Polite by default**: worker defaults to `delay_ms=20`, `parallelism=2`; the PoliteBench demo shows the real cost of `delay=400ms/parallel=1` versus fast concurrency.
- **Real sites only**: smoke tests and all 13 demos run against public sandbox sites (`books.toscrape.com`, `quotes.toscrape.com`, `python.org`); no mock data.