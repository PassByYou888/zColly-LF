# Worker Environment Notes

zColly-LF 的后端 worker 是 Go 程序 `src\go\collyworker`，不是 Python 包，因此这里不放 pip requirements。

## 需要准备

- Go 1.25 或更新版本（构建 `collyworker.exe`）。
- 模块依赖：`github.com/gocolly/colly/v2 v2.3.0`，版本与校验和固定在 `src\go\collyworker\go.mod` 与 `go.sum`。
- 构建后把 `collyworker.exe` 放到仓库根目录的 `deploy\collyworker.exe`（`deploy\` 不提交到 Git）。
- 若默认代理不可达，可设置 `GOPROXY=https://goproxy.cn,direct` 与 `GOSUMDB=sum.golang.google.cn`。

## 构建命令

```powershell
Push-Location src\go\collyworker
go build -o ..\..\..\deploy\collyworker.exe .
Pop-Location
```

服务端 `src\collylf\engine.py` 会按以下顺序查找 worker：环境变量 `COLLY_LF_WORKER`、配置 `worker_exe`、`deploy\collyworker.exe`、`bin\collyworker.exe`、`PATH`。