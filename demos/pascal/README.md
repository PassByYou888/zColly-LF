# zColly-LF Pascal Demos

本目录是 zColly-LF 的 Pascal 实际应用演示集合：**1 个命令行工作台（1528）+ 11 个 Lazarus/FPC 图形应用（1529–1539）+ 1 个 Delphi 轻量兼容示例（1540）**，共 13 个 Demo。全部通过 Pascal 客户端、LingoFuse IPC（`ipc:colly`）调用真实的 gocolly/colly v2.3.0 后端，不使用模拟数据。

相较前几个项目，本项目按用户要求把 Demo 数量扩充到 13 个，并尽量围绕真实业务场景（站点地图、商品采集、价格告警、名言素材库、分页收割、断链巡检、SEO 体检、robots 合规、Sitemap 生成、联系人/资源抽取、礼貌抓取基准）。

## 演示一览

- **1528 zColly AllInOne**：命令行工作台，一次覆盖 info、health、fetch、零拷贝 Blob、extract（books/quotes）、crawl、links、audit、robots、sitemap、contacts、错误码共 13 项，实测 `CLI_ALL 13/13`、`CLI_ALL_OK`。
- **1529 zColly SiteMapper**：站点地图生成器，抓取站点页面并记录 URL、深度、HTTP 状态、标题，导出 `site_map.csv`（实测 8 页 / 140 链接）。
- **1530 zColly CatalogCollector**：商品目录采集器，按 CSS 选择器采集 20 条书名、价格、库存、详情链接并导出 `catalog_books.csv`。
- **1531 zColly PriceMonitor**：价格监控告警器，采集商品价格并与阈值（默认 £30）比较，输出 LOW/ABOVE 与最便宜商品，导出 `price_alerts.csv`。
- **1532 zColly QuoteExtractor**：名言采集器，抽取名言文本、作者、标签并导出 `quotes.csv`。
- **1533 zColly PaginationHarvester**：分页收割机，自动拼接 `/page/N/` 逐页调用 extract，跨页汇总并去重作者，实测 3 页 / 30 条 / 20 位作者。
- **1534 zColly LinkAuditor**：链接巡检器，批量调用 audit 检查 HTTP 状态，标记 404 断链并导出 `link_audit.csv`（实测 3 个 URL：正常 2，断链 1）。
- **1535 zColly SeoInspector**：SEO 体检器，检查 title、meta、canonical、OG、H1、图片 alt、外链、字数并导出 `seo_audit.txt`。
- **1536 zColly RobotsChecker**：robots.txt 合规检查器，解析规则并逐条判定路径允许/禁止，导出 `robots_report.txt`（python.org：找到 2 条规则，测试允许 2、禁止 2）。
- **1537 zColly SitemapBuilder**：Sitemap 生成器，抓取站点页面并生成标准 `sitemap_generated.xml`（实测 4 个 URL）。
- **1538 zColly ContactExtractor**：联系人与资源抽取器，扫描站点邮箱、社交链接、外部域名、文档资源，导出 `contacts_report.csv`（python.org 4 页：社交 6、外域 55）。
- **1539 zColly PoliteBench**：礼貌抓取基准，对比 `delay=0ms/parallel=4` 与 `delay=400ms/parallel=1`，导出 `polite_bench.csv`（实测 5047ms vs 36610ms）。
- **1540 zColly DelphiCompat**：Delphi 37 Win64 兼容示例，覆盖 Info、Health、Fetch、Extract、Audit、Robots、Sitemap、Contacts 与错误码，输出 `DELPHI_COMPAT 10/10`、`DELPHI_COMPAT_OK`。

## 图形 Demo 用法

双击对应可执行文件即可交互使用。所有图形 Demo 均支持自动运行模式：

```powershell
_1529_zColly_SiteMapper.exe --auto --base=<repo-dir>
_1530_zColly_CatalogCollector.exe --auto --base=<repo-dir>
_1531_zColly_PriceMonitor.exe --auto --base=<repo-dir> --extra=30
_1532_zColly_QuoteExtractor.exe --auto --base=<repo-dir>
_1533_zColly_PaginationHarvester.exe --auto --base=<repo-dir> --extra=3
_1534_zColly_LinkAuditor.exe --auto --base=<repo-dir>
_1535_zColly_SeoInspector.exe --auto --base=<repo-dir>
_1536_zColly_RobotsChecker.exe --auto --base=<repo-dir>
_1537_zColly_SitemapBuilder.exe --auto --base=<repo-dir> --extra=4
_1538_zColly_ContactExtractor.exe --auto --base=<repo-dir> --extra=4
_1539_zColly_PoliteBench.exe --auto --base=<repo-dir> --extra=3
```

通用选项：`--base=<服务仓库目录>`、`--url=<输入1>`、`--extra=<输入2>`、`--json=<result.json>`、`--log=<run.log>`、`--shot=<screen.png>`。自动模式完成后写入结果 JSON、运行日志并截取窗口 PNG，日志末尾有 `DEMO_OK`。实际业务导出文件（CSV/TXT/XML）写到 exe 所在目录。

## 命令行 Demo 用法

```powershell
_1528_zColly_AllInOne.exe --json=result.json --log=run.log
zColly_Compat.exe --base=<repo-dir>
```

## 构建

在演示目录执行：

```powershell
powershell -ExecutionPolicy Bypass -File build_q_demo.ps1
```

脚本会用 lazbuild 编译 1529–1539，用 FPC 编译 1528 命令行工作台；检测到 Delphi 37 时用 dcc64 编译 1540。公共单元 `Colly.*.pas` 与 `lingofuse_*.pas` 位于 `Common\`，由仓库 `clients\pascal\` 同步生成；Z 核心单元暂存在 `Temp\zcore\`，不随仓库提交。所有运行产物放在 `Binary\`，截图与结果证据归档到 `screenshots\`。

## 本次实跑记录

2026-12-25 编译并实跑：1528 CLI 13/13；1529–1539 共 11 个图形 Demo 全部退出码 0 且日志 `DEMO_OK`；1540 Delphi 兼容示例 10/10 且输出 `DELPHI_COMPAT_OK`。仓库 `screenshots\` 归档 11 张真实 PNG 截图；Q 盘工作副本另保留每个 Demo 的 result JSON 与 run.log。


## 2026-12-25 补充实际应用 Demo（1589–1591，实跑与截图）

本次全部新增 Demo 均按知识库 UI 刚性红线用 `.lfm` + `.pas` 成对实现（`{$R *.lfm}`、`Application.Scaled := False`、正文 `Font.Height = -16`），全部经 `lazbuild` 编译并通过 `--auto` 实跑，日志末尾 `DEMO_OK`；截图为真实窗口 PNG（归档在 `screenshots\`），业务导出文件写在 Q 盘工作副本的 `Binary\`。

- **1589 `_1589_zColly_NewsDigest`** — 技术新闻摘要器：抽取 python.org 博客新闻列表并导出 CSV；实跑：采集 14 条新闻，导出 news_digest.csv；截图 `screenshots\1589_zColly_NewsDigest.png`。
- **1590 `_1590_zColly_PageHealthBoard`** — 站点健康巡检板：5 个 URL 批量体检，含 1 个真实 404；实跑：巡检 5 页：HTTP 2xx 4 页，异常 1 页；截图 `screenshots\1590_zColly_PageHealthBoard.png`。
- **1591 `_1591_zColly_PageReader`** — 清爽阅读器：单页正文抽取并归档阅读稿；实跑：阅读稿 page_reader.txt：HTTP 200，正文 1460 字符，22 条链接；截图 `screenshots\1591_zColly_PageReader.png`。

常用运行方式（示例）：

```powershell
.\Binary\_1589_zColly_NewsDigest.exe --auto --base=<demo-dir> --json=result.json --log=run.log --shot=screen.png
```

每个新增 GUI Demo 都接受 `--auto --base=<demo-dir> --json=<result.json> --log=<run.log> --shot=<screen.png>`，并支持 `--url=` / `--input1=` / `--extra=` / `--input2=` 覆盖默认输入；默认值均指向可访问的真实公开站点，可直接点击窗口按钮复跑。
