# Source Data Notes

本目录记录上游项目、公开测试站点与实测证据口径；不重新分发抓取到的网页原文或第三方内容。

## Upstream

- Project: gocolly/colly (colly v2)
- Version tested: v2.3.0
- License: Apache-2.0
- Repository: https://github.com/gocolly/colly
- Go module: `github.com/gocolly/colly/v2 v2.3.0`

## Public sites used for real smoke and demo runs

- `https://books.toscrape.com/` — sandbox bookstore, 20 products per page, used for fetch / extract / catalog / price monitor / SEO / audit.
- `https://books.toscrape.com/this-page-does-not-exist-404` — deliberate HTTP 404 target for error/diagnostic checks.
- `https://quotes.toscrape.com/` — sandbox quote listing with pagination `/page/N/`, used for extract / crawl / links / sitemap / pagination / polite benchmark.
- `https://www.python.org/` — public robots.txt with `User-agent: *` rules, used for robots checker / contacts / asset extraction.

## Evidence

- `tests/lf_client_smoke.py`: 19 LingoFuse end-to-end checks; recorded `LF_SMOKE_OK 19/19`.
- Pascal client smoke: 15 checks; recorded `COLLY_CLIENT_SMOKE 15/15`, `COLLY_CLIENT_OK`.
- Demos 1528-1540: real service runs; screenshots and result JSON/logs under `demos/pascal/screenshots/`.