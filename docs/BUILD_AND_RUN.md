# Build and Run

## 1. Go worker environment

zColly-LF wraps `gocolly/colly v2.3.0` through a small Go worker that reads one JSON request on stdin and writes one JSON response on stdout.

```powershell
# from the repository root
Push-Location src\go\collyworker
go build -o ..\..\..\deploy\collyworker.exe .
Pop-Location
```

Requirements: Go 1.25+; module dependency `github.com/gocolly/colly/v2 v2.3.0` is pinned by `go.mod` and `go.sum`. If the default module proxy is unreachable, set `GOPROXY=https://goproxy.cn,direct` and `GOSUMDB=sum.golang.google.cn`. `deploy\` is local-only and not committed; the service looks for the worker via `COLLY_LF_WORKER`, config `worker_exe`, `deploy\collyworker.exe`, `bin\collyworker.exe`, then `PATH`.

## 2. Python service

The service uses the system Python with the `lingofuse` package available; no extra pip packages are needed. Start from the repository root:

```powershell
python -X utf8 colly_lf_service.py
python -X utf8 colly_lf_service.py --info
python -X utf8 colly_lf_service.py --selftest
```

Optional background start on Windows:

```powershell
.\scripts\start_service.ps1 -Python "<python-exe>"
```

The service prints App `Colly`, endpoint `ipc:colly`, backend version and spool directory in `--info` mode. Logs are written under `logs\`. Copy LingoFuse native DLLs (`LingoFuse64.dll`, `z_ipc_64.dll`, `mimalloc64.dll`, `mimalloc-redirect.dll`) into local `deploy\`.

## 3. Smoke tests

LingoFuse end-to-end smoke (live service required):

```powershell
python -X utf8 tests\lf_client_smoke.py ipc:colly
```

Expected: `LF_SMOKE_OK 19/19`.

Pascal client smoke (optional, requires FPC and Z core units):

```powershell
fpc -Mdelphi -Fu. -Fu.<repo>\demos\pascal\zcore -Fu.lf -FU<dcu-dir> -o<exe> colly_client_smoke.pas
```

Expected: `COLLY_CLIENT_SMOKE 15/15`, `COLLY_CLIENT_OK`.

## 4. Build the Pascal demos

Requirements: FPC 3.2.2 and Lazarus with LCL. The complete Z core library is bundled in the repository at `demos\pascal\zcore`. For the optional Delphi demo, Delphi 37 Win64 (`dcc64`) must be installed.

```powershell
powershell -File demos\pascal\build_demo.ps1
```

The script builds 11 Lazarus/FPC projects (1529-1539) with `lazbuild`, builds the 1528 CLI with FPC, then builds the Delphi compatibility demo (1540) when `dcc64` is found. Output executables go to `demos\pascal\Binary\`; DLLs from `deploy\` are copied there too.

## 5. Run the demos

CLI workbench:

```powershell
demos\pascal\Binary\_1528_zColly_AllInOne.exe --json=result.json --log=run.log
```

GUI auto mode (the `--base` option points at the service repo if executables are elsewhere):

```powershell
demos\pascal\Binary\_1529_zColly_SiteMapper.exe --auto --base=<repo-dir>
demos\pascal\Binary\_1530_zColly_CatalogCollector.exe --auto --base=<repo-dir>
demos\pascal\Binary\_1531_zColly_PriceMonitor.exe --auto --base=<repo-dir> --extra=30
demos\pascal\Binary\_1532_zColly_QuoteExtractor.exe --auto --base=<repo-dir>
demos\pascal\Binary\_1533_zColly_PaginationHarvester.exe --auto --base=<repo-dir> --extra=3
demos\pascal\Binary\_1534_zColly_LinkAuditor.exe --auto --base=<repo-dir>
demos\pascal\Binary\_1535_zColly_SeoInspector.exe --auto --base=<repo-dir>
demos\pascal\Binary\_1536_zColly_RobotsChecker.exe --auto --base=<repo-dir>
demos\pascal\Binary\_1537_zColly_SitemapBuilder.exe --auto --base=<repo-dir> --extra=4
demos\pascal\Binary\_1538_zColly_ContactExtractor.exe --auto --base=<repo-dir> --extra=4
demos\pascal\Binary\_1539_zColly_PoliteBench.exe --auto --base=<repo-dir> --extra=3
```

Delphi compatibility:

```powershell
demos\pascal\Binary\zColly_Compat.exe <repo-dir>
```

Common options: `--base=<repo-dir>`, `--url=<input1>`, `--extra=<input2>`, `--json=<result.json>`, `--log=<run.log>`, `--shot=<screen.png>`. Auto mode writes result JSON, run log and a real window screenshot, then closes; the log ends with `DEMO_OK`. Business export files (CSV/TXT/XML) are written next to the executable.

## Notes

- The Pascal service manager can start `colly_lf_service.py` automatically; pass `--base=<repo-dir>` if the executable is far from the repository.
- Spooled blobs and job input files live under `spool\`; the service removes stale files after 24 hours.
- Running new GUI executables directly from a network share can trigger Windows security prompts; copy `Binary\` to a local folder first if needed.
- Only public sandbox sites are used in smoke and demos (see `source-data\README.md`).