# zColly-LF

> **Z 系开源项目导航**：本项目属于 Z 系开源生态。项目入口 [zpascal.net](https://zpascal.net) · 能力与下载总览 [zpascal.net](https://zpascal.net/) · 桌面工作台 [Z-Studio](https://zpascal.net/zstudio.html) · 开源主页 [GitHub @PassByYou888](https://github.com/PassByYou888) · 问题反馈 [Issues](https://github.com/PassByYou888/zColly-LF/issues)

> 中文版：[README.md](README.md) | English version: [README_en.md](README_en.md)

把 **gocolly/colly v2.3.0** 的 Go 通用爬虫能力，通过 **LingoFuse** 接入 **Pascal** 的多语言接口工程：服务端固定为 LingoFuse JSON v1 协议（App `Colly`，端点 `ipc:colly`），今天只有 Pascal 客户端，未来可按同一协议接入 30 多种语言。

## 能做什么

- 单页抓取：`colly.fetch` 返回标题、正文文本、状态码、站内外链接与响应摘要，支持 `save_blob=true` 零拷贝结果文件。
- 结构化抽取：`colly.extract` 用 CSS 选择器（`row_selector` + 最多 30 个字段，支持 `attr` 与 `all`）抽取表格/商品/名言等结构化行。
- 站点抓取：`colly.crawl` 使用 colly 的 Collector/OnHTML/OnResponse/OnError/LimitRule/Async，按 `max_depth`、`max_pages`、`delay_ms`、`parallelism` 抓取页面树。
- 链接分析：`colly.links` 返回去重链接集与站内/站外统计。
- 批量审计：`colly.audit` 批量检查最多 20 个 URL 的状态码、标题、meta、canonical、OG、H1、图片 alt、外链与字数。
- robots 合规：`colly.robots` 解析 `robots.txt` 规则并判定待测 URL 允许/禁止，缺失 robots 视为允许。
- Sitemap 生成：`colly.sitemap` 抓取站点页面并输出标准 `<urlset>` XML。
- 联系人/资源抽取：`colly.contacts` 扫描邮箱、社交链接、外部域名、文档/压缩包资源与外部链接。
- 零拷贝接口：`save_blob=true` 时服务端把结果写入 spool 文件并返回路径、大小、SHA-256；Pascal 端用文件映射只读访问。
- Pascal 客户端：`clients\pascal\` 下 7 个单元，支持 Delphi 与 FPC/Lazarus；服务管理器可自动查找并拉起 `colly_lf_service.py`。

## 快速开始

1. 准备 Go 1.25+，构建 colly worker（模块依赖 `github.com/gocolly/colly/v2 v2.3.0` 已固定在 `go.mod`/`go.sum`）：

```powershell
Push-Location src\go\collyworker
go build -o ..\..\..\deploy\collyworker.exe .
Pop-Location
```

2. 把本机 LingoFuse 运行库 DLL 放进本地 `deploy\`（该目录不提交 Git），并在 `config\service.local.json` 按需覆盖 `worker_exe` 或 `spool_dir`（该文件不提交）。

3. 在仓库根目录启动服务：

```powershell
python -X utf8 colly_lf_service.py
python -X utf8 colly_lf_service.py --info
```

4. 运行服务冒烟测试（需要服务在线）：

```powershell
python -X utf8 tests\lf_client_smoke.py ipc:colly
```

预期：`LF_SMOKE_OK 19/19`。

5. 编译并运行 Pascal Demo（源码在 `demos\pascal\`）：

```powershell
$env:Z_CORE_DIR = '<zcore-dir>'
powershell -File demos\pascal\build_demo.ps1
demos\pascal\Binary\_1528_zColly_AllInOne.exe --json=result.json --log=run.log
demos\pascal\Binary\_1529_zColly_SiteMapper.exe --auto --base=<repo-dir>
```

## 服务 API 摘要

请求为 LingoFuse call：`app=Colly`，API 名如 `colly.fetch`，参数是 JSON 对象；响应统一为 `{ "ok": true, "v": 1, "api": "...", "data": {...}, "meta": {...} }`，失败为 `{ "ok": false, "v": 1, "error": {"code":"...","message":"...","detail":"..."} }`。

- `colly.info`：服务名、版本、App、端点、后端版本、worker 路径与可用性、并发上限。
- `colly.health`：`status`、`backend_ready`、`active_jobs`、`jobs_total`、`jobs_ok`、`jobs_failed`、`uptime_s`。
- `colly.ping`：返回 `{pong:true, ts}`。
- `colly.fetch`：`{url, save_blob?, blob_format?}`。
- `colly.extract`：`{url, rules:{row_selector, fields[]}}`。
- `colly.crawl`：`{url, max_depth?, max_pages?, delay_ms?, parallelism?, timeout_ms?, save_blob?}`。
- `colly.links`：`{url, max_depth?, max_pages?, delay_ms?, parallelism?, save_blob?}`。
- `colly.audit`：`{urls[], timeout_ms?, save_blob?}`。
- `colly.robots`：`{url, urls_to_test[]?}`。
- `colly.sitemap`：`{url, max_depth?, max_pages?, save_blob?}`。
- `colly.contacts`：`{url, max_depth?, max_pages?, save_blob?}`。
- `colly.bye`、`colly.shutdown`：客户端告别与服务正常退出。

错误码：`BAD_REQUEST`、`INVALID_URL`、`INVALID_RULE`、`BACKEND_UNAVAILABLE`、`JOB_TIMEOUT`、`JOB_FAILED`、`TOO_MANY_URLS`、`BUSY`、`INTERNAL`。完整字段与示例见 `docs\API.md`。

## 仓库结构

- `colly_lf_service.py`：LingoFuse 服务入口（App `Colly`）。
- `src\collylf\`：`config.py`、`proto.py`、`rules.py`、`engine.py`（任务队列、信号量并发、超时、spool 清理与 blob）、`lfbridge.py`。
- `src\go\collyworker\`：Go worker（`main.go`、`go.mod`、`go.sum`），真正使用 colly v2 Collector 完成 8 种 mode。
- `clients\pascal\`：`Colly.Types`、`Colly.Json`、`Colly.Protocol`、`Colly.Client`、`Colly.Blob`、`Colly.Service.Manager`、`Colly.Facade` 与 `lf\` 绑定。
- `demos\pascal\`：1 个命令行工作台（1528）、14 个实际应用 Lazarus/FPC Demo（1529–1539、1589–1591）、1 个 Delphi 兼容示例（1540）、共享 Demo Kit、实跑截图与说明。
- `docs\`：`API.md`、`PASCAL_CLIENT.md`、`BUILD_AND_RUN.md`、`ECOSYSTEM.md`。
- `tests\lf_client_smoke.py`（19 项 LingoFuse 端到端冒烟）、`scripts\start_service.ps1`、`source-data\`、`requirements\`、`LICENSES\`、`THIRD_PARTY_NOTICES.md`、`LICENSE`、`llms.txt`。

## 依赖关系

- Go 运行时依赖：`github.com/gocolly/colly/v2 v2.3.0`（Apache-2.0）及其 `go.mod` 传递依赖；不依赖模型权重或 GPU。
- Python：服务使用系统 Python 与本地安装的 `lingofuse` 包（MIT，不随仓库分发），无需额外 pip 依赖。
- LingoFuse 原生侧：本地 `deploy\` 中四个 DLL（不随 Git 分发）；Pascal 侧使用 `clients\pascal\lf\lingofuse_import.pas` 与 `lingofuse_helper.pas`（MIT，未修改）。
- Pascal 编译依赖：FPC 3.2.2、Lazarus LCL（1529–1539）、Delphi 37 Win64（可选，仅 1540）、Z 核心单元（来自本机核心库，不随仓库分发）。
- 参考项目：zTrafilatura-LF、zYtDlp-LF（服务端骨架、Pascal 客户端单元与 Demo 布局）、zScrapling-LF、zCrawl-LF；上游 gocolly/colly（https://github.com/gocolly/colly）。

## 技术体系构成

- **S07 跨语言 RPC 与分布式系统**：LingoFuse 服务（App `Colly`，端点 `ipc:colly`）、JSON envelope v1 协议、Pascal 客户端 7 单元、服务自动拉起管理与零拷贝 Blob 映射。
- **通用爬虫与结构化抽取管线**：Go colly 子进程 worker（Collector/OnHTML/OnResponse/OnError/LimitRule/Async）、CSS 选择器抽取、robots 解析、sitemap 生成、联系人/资源扫描、并发信号量与任务超时、文件 SHA-256 校验。

## 代码量统计

只统计仓库内源码文件（排除 `Binary`、`Temp`、`logs`、`deploy`、`spool`、`__pycache__`、配置、Markdown 文档与图片）。统计口径：物理行数；代码行排除空行与纯注释行。

- 共 65 个代码文件，19,680 物理行，17,158 代码行（含 11 个 `.lfm` 窗体的 1,573 行）。
- Go：1 个文件，1,266 物理行，1,211 代码行（`collyworker`）。
- Python：8 个文件，1,102 物理行，939 代码行（服务入口、`src\collylf\*`、`tests\*`）。
- Pascal：43 个文件（`.pas/.lpr/.dpr`），15,617 物理行，13,326 代码行（客户端 7 单元、LingoFuse 绑定 2 单元、Demo 1528–1540、`CollyDemo.Kit` 与 `demos\pascal\Common` 库副本）。
- Lazarus 窗体：11 个文件，1,573 物理行（1529–1539 的 `.lfm`）。
- PowerShell：2 个文件，122 物理行，109 代码行（`scripts\start_service.ps1`、`demos\pascal\build_demo.ps1`）。

## Demo 与真实截图

Demo 编号沿用 z 系列 Q 盘约定。本次共 13 个 Demo：1 个命令行工作台 + 11 个实际应用 Lazarus/FPC 图形应用 + 1 个 Delphi 兼容示例。全部使用真实 gocolly/colly v2.3.0 后端与真实公开站点运行，GUI 日志均出现 `DEMO_OK`，截图均为自动运行后的真实窗口截图。

**1528 zColly AllInOne**：命令行工作台，一次覆盖 info、health、fetch、零拷贝 Blob、extract（books/quotes）、crawl、links、audit、robots、sitemap、contacts、错误码共 13 项，实测 `CLI_ALL 13/13`、`CLI_ALL_OK`。

**1529 zColly SiteMapper**：站点地图生成器，抓取 quotes.toscrape.com 8 页、140 条链接（站内 124 / 站外 16），导出 `site_map.csv`。

![zColly SiteMapper 1529](demos/pascal/screenshots/1529_zColly_SiteMapper.png)

**1530 zColly CatalogCollector**：商品目录采集器，采集 books.toscrape.com 20 条书名、价格、库存与详情链接并导出 `catalog_books.csv`。

![zColly CatalogCollector 1530](demos/pascal/screenshots/1530_zColly_CatalogCollector.png)

**1531 zColly PriceMonitor**：价格监控告警器，阈值 £30 下低于阈值 7 条 / 高于 13 条，最便宜 `Starving Hearts` £13.99，导出 `price_alerts.csv`。

![zColly PriceMonitor 1531](demos/pascal/screenshots/1531_zColly_PriceMonitor.png)

**1532 zColly QuoteExtractor**：名言采集器，抽取 10 条名言的文本、作者、标签并导出 `quotes.csv`。

**1533 zColly PaginationHarvester**：分页收割机，自动拼接 `/page/N/` 连续采集 3 页 / 30 条 / 20 位作者，导出 `pagination_quotes.csv`。

**1534 zColly LinkAuditor**：链接巡检器，批量巡检 3 个 URL：正常 2、404 断链 1，导出 `link_audit.csv`。

**1535 zColly SeoInspector**：SEO 体检器，检查 HTTP 200、308 词、20 张图、缺 alt 0，导出 `seo_audit.txt`。

**1536 zColly RobotsChecker**：robots.txt 合规检查器，python.org 找到 2 条规则，测试路径允许 2、禁止 2，导出 `robots_report.txt`。

**1537 zColly SitemapBuilder**：Sitemap 生成器，生成 4 个 URL、367 字节标准 `sitemap_generated.xml`。

**1538 zColly ContactExtractor**：联系人与资源抽取器，扫描 python.org 4 页，社交链接 6、外域 55，导出 `contacts_report.csv`。

![zColly ContactExtractor 1538](demos/pascal/screenshots/1538_zColly_ContactExtractor.png)

**1539 zColly PoliteBench**：礼貌抓取基准，快速并发（0ms/4）5047ms vs 礼貌限速（400ms/1）36610ms，导出 `polite_bench.csv`。

![zColly PoliteBench 1539](demos/pascal/screenshots/1539_zColly_PoliteBench.png)

**1540 zColly DelphiCompat**：Delphi 37 Win64 兼容示例，覆盖 Info、Health、Fetch、Extract、Audit、Robots、Sitemap、Contacts 与错误码，输出 `DELPHI_COMPAT 10/10`、`DELPHI_COMPAT_OK`。

## 关于作者

**老张（Lao Zhang）** — 独立开发者，z 系列开源工具。
