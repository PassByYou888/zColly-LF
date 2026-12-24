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