# zColly-LF Service API

App: `Colly`. Endpoint: `ipc:colly`. Protocol version: `1`. Backend: gocolly/colly v2.3.0 (Go worker `collyworker.exe`).

Every call carries UTF-8 JSON text through LingoFuse string-bytes handles.

Request envelope:

```json
{"v": 1, "seq": 7, "data": {"url": "https://books.toscrape.com/"}}
```

Success response:

```json
{"ok": true, "v": 1, "api": "colly.fetch", "data": {}, "meta": {"elapsed_ms": 1310.5, "ts": 1766600000}}
```

Failure response:

```json
{"ok": false, "v": 1, "api": "colly.fetch", "error": {"code": "INVALID_URL", "message": "..."}, "meta": {}}
```

## Common parameters

- `url`: single HTTP/HTTPS URL (required for fetch/crawl/extract/links/robots/sitemap/contacts).
- `urls`: array of URLs for `colly.audit`, up to 20 after de-duplication.
- `max_depth`: crawl depth, 0 to 4, default 0.
- `max_pages`: page limit, 1 to 100, default 20 for crawl; links/sitemap/contacts default to 1 when omitted.
- `delay_ms`: per-request delay in milliseconds, 0 to 2000, default 20.
- `parallelism`: concurrent request slots, 1 to 8, default 2.
- `timeout_ms`: per-job request timeout, 2000 to 60000, default 15000.
- `save_blob`: when true, the result data is written to a spool file and returned as a `blob` reference.
- `blob_format` / legacy `format`: `json` (default) or `text`; text writes `.txt` for `data.text`/`data.content`, `.xml` for `data.xml`, otherwise JSON text.

The worker uses colly `Async(true)`, `MaxDepth(depth+1)`, `MaxBodySize(6 MB)`, `LimitRule`, `OnHTML`, `OnResponse` and `OnError`.

## `colly.info`

Returns `service`, `version`, `app`, `endpoint`, `backend`, `backend_version`, `worker_exe`, `worker_available`, `max_parallel`, `clients`.

## `colly.health`

Returns `status`, `backend_ready`, `active_jobs`, `jobs_total`, `jobs_ok`, `jobs_failed`, `uptime_s`.

## `colly.ping`

Returns `{pong: true, ts: ...}`.

## `colly.fetch`

Fetch one page and return `url`, `final_url`, `status`, `title`, `text`, `text_len`, `content_type`, `links_count`, `links[]` (url, text, internal), `elapsed_ms`. With `save_blob=true` returns `blob` plus summary scalars.

## `colly.extract`

Extract structured rows with CSS selectors.

Parameters: `url`, `rules` object:

```json
{
  "row_selector": "article.product_pod",
  "fields": [
    {"name": "title", "selector": "h3 a", "attr": "title"},
    {"name": "price", "selector": "p.price_color"},
    {"name": "tags", "selector": "a.tag", "all": true}
  ]
}
```

Each field supports `selector`, optional `attr` (attribute instead of text) and optional `all` (collect all matches, joined by `, ` with a `values[]` array). Up to 30 fields. Response: `url`, `final_url`, `status`, `title`, `columns[]`, `rows[]` (each with `fields[]` and `map{}`), `row_count`, `elapsed_ms`.

## `colly.crawl`

Crawl from `url` using colly's visited-URL deduplication and the configured depth/page/concurrency/delay limits.

Response `data`: `start_urls[]`, `pages[]` (url, depth, status, title, content_type, text_len, text_excerpt, links_count, elapsed_ms), `total_pages`, `pages_ok`, `pages_error`, `total_links`, `internal_links`, `external_links`, `max_depth_seen`, `elapsed_ms`. `save_blob=true` writes the whole crawl summary to spool.

## `colly.links`

Uses the same crawl engine and returns the link set with internal/external split, deduplicated link list, and page counters: `links[]` (url, source, text, internal), `internal_links`, `external_links`, `total_links`, `total_pages`, `pages_ok`, `pages_error`, `elapsed_ms`.

## `colly.audit`

Batch HTTP audit. Parameters: `urls[]` (1 to 20 URLs). Response: `items[]` and counters `count`, `ok_count`, `error_count`. Each item includes `url`, `final_url`, `ok`, `status`, `content_type`, `elapsed_ms`, `title`, `meta_description`, `canonical`, `og_title`, `og_image`, `lang`, `h1_count`, `h1s[]`, `img_count`, `img_missing_alt`, `link_count`, `internal_links`, `external_links`, `word_count`, `bytes`.

## `colly.robots`

Fetch and parse `robots.txt` for `url`.

Optional `urls_to_test[]`: URLs to judge against the parsed rules. Response: `url`, `robots_url`, `status`, `found`, `content`, `rules[]` (agent, allow, path), `sitemaps[]`, `checked[]` (url, allowed, rule). Missing robots.txt (404) sets `found=false` and treats all paths as allowed. Rule selection prefers a group naming `zcolly-lf` or containing `colly`, otherwise `User-agent: *`; longest matching path wins and ties favor Allow.

## `colly.sitemap`

Crawl pages and emit a standard `<urlset>` XML sitemap. Response: `url`, `urls[]`, `url_count`, `xml`, `pages_scanned`, `elapsed_ms`.

## `colly.contacts`

Scan pages for contact and asset intelligence. Response: `start_urls[]`, `pages_scanned`, `emails[]`, `assets[]` (source, url, text, internal; `.pdf/.zip/.docx` and similar files), `social_links[]` (github/twitter/x/linkedin/facebook/youtube/weibo/bilibili/instagram/t.me/discord.gg), `external_domains[]`, `external_links[]`, `elapsed_ms`.

## `colly.bye` and `colly.shutdown`

`bye` records a client goodbye; `shutdown` asks the service to exit gracefully.

## Error codes

`BAD_REQUEST`, `INVALID_URL`, `INVALID_RULE`, `BACKEND_UNAVAILABLE`, `JOB_TIMEOUT`, `JOB_FAILED`, `TOO_MANY_URLS`, `BUSY`, `INTERNAL`.