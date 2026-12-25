# zColly-LF Demo Ledger

- **1528 AllInOne CLI**：全部 8 种 mode + 错误码共 13 项，`CLI_ALL 13/13`，`CLI_ALL_OK`。
- **1529 SiteMapper**：crawl，8 页 / 140 链接 / 124 站内，导出 `site_map.csv`，`DEMO_OK`。
- **1530 CatalogCollector**：extract books，20 条商品，导出 `catalog_books.csv`，`DEMO_OK`。
- **1531 PriceMonitor**：extract books + £30 阈值，低于阈值 7 条，最便宜 £13.99，`DEMO_OK`。
- **1532 QuoteExtractor**：extract quotes，10 条名言，导出 `quotes.csv`，`DEMO_OK`。
- **1533 PaginationHarvester**：extract 3 页，30 条 / 20 位作者，导出 `pagination_quotes.csv`，`DEMO_OK`。
- **1534 LinkAuditor**：audit 3 个 URL，正常 2、断链 1（HTTP 404），导出 `link_audit.csv`，`DEMO_OK`。
- **1535 SeoInspector**：audit 1 个 URL，HTTP 200、308 词、20 张图、缺 alt 0，`DEMO_OK`。
- **1536 RobotsChecker**：robots，python.org 2 条规则，测试允许 2、禁止 2，`DEMO_OK`。
- **1537 SitemapBuilder**：sitemap，4 个 URL、367 字节 XML，导出 `sitemap_generated.xml`，`DEMO_OK`。
- **1538 ContactExtractor**：contacts，扫描 4 页，社交 6、外域 55，导出 `contacts_report.csv`，`DEMO_OK`。
- **1539 PoliteBench**：crawl 两种配置，快速 5047ms / 礼貌 36610ms，导出 `polite_bench.csv`，`DEMO_OK`。
- **1540 DelphiCompat**：info/health/fetch/extract/audit/robots/sitemap/contacts，`DELPHI_COMPAT 10/10`，`DELPHI_COMPAT_OK`。

全部截图均为自动运行后的真实窗口截图，归档在 `screenshots\`；业务导出文件位于 `Binary\`。Q 盘工作副本另保留每个 Demo 的 result JSON 与 run.log。

## 补充 Demo 验收（2026-12-25，1589–1591）

- **1589 NewsDigest**：技术新闻摘要器：抽取 python.org 博客新闻列表并导出 CSV；实跑结果：采集 14 条新闻，导出 news_digest.csv；`DEMO_OK`；截图 `screenshots\1589_zColly_NewsDigest.png`。
- **1590 PageHealthBoard**：站点健康巡检板：5 个 URL 批量体检，含 1 个真实 404；实跑结果：巡检 5 页：HTTP 2xx 4 页，异常 1 页；`DEMO_OK`；截图 `screenshots\1590_zColly_PageHealthBoard.png`。
- **1591 PageReader**：清爽阅读器：单页正文抽取并归档阅读稿；实跑结果：阅读稿 page_reader.txt：HTTP 200，正文 1460 字符，22 条链接；`DEMO_OK`；截图 `screenshots\1591_zColly_PageReader.png`。

新增 GUI 均为 `.lfm` + `.pas` 成对实现并通过实机复验，源码与截图已同步到 `demos\pascal\`；Q 盘工作副本保留各自的 `result.json` 与 `run.log`。
