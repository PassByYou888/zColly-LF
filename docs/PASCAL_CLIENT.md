# zColly-LF Pascal Client

`clients\pascal\` holds the official Pascal bridge: FPC 3.2.2 / Lazarus compatible and Delphi 37 Win64 compatible. It talks to the LingoFuse service through App `Colly`, endpoint `ipc:colly`, with UTF-8 JSON text envelopes.

## Units

- `Colly.Types.pas` — constants, API names, timeouts and typed records (`TCollyBlobRef`, `TCollyServiceInfo`, `TCollyHealth`, universal `TCollyResult` with `Summary`).
- `Colly.Json.pas` — non-mutating JSON lookups and fresh-root parsing; getters are type-tolerant and fall back to defaults when a key's JSON type differs between modes.
- `Colly.Protocol.pas` — request builders (`CollyBuildParamsRequest`, `CollyBuildUrlParams`, `CollyBuildExtractParams`, `CollyBuildCrawlParams`, `CollyBuildAuditParams`) and response parsers.
- `Colly.Client.pas` — transport layer (mesh/refcount/LingoFuse call) plus per-API methods (`Fetch`, `Crawl`, `Extract`, `Links`, `Audit`, `Robots`, `Sitemap`, `Contacts`, `Bye`, `Shutdown`).
- `Colly.Blob.pas` — read-only Windows file mapping (`CreateFileMapping + MapViewOfFile`) for spool blobs.
- `Colly.Service.Manager.pas` — locates `colly_lf_service.py` and a Python interpreter, starts the service when needed and waits for readiness.
- `Colly.Facade.pas` — `TCollyFacade`: automatic service ensure plus convenient `*Url` wrappers.
- `lf\lingofuse_import.pas`, `lf\lingofuse_helper.pas` — unmodified LingoFuse Pascal bindings (MIT).

## Typical use

```pascal
uses Colly.Types, Colly.Facade;

F := TCollyFacade.Create(BaseDir, COLLY_DEFAULT_ENDPOINT, True);
try
  if not F.EnsureService then
    raise Exception.Create(F.LastMessage.Text);

  R := F.FetchUrl('https://books.toscrape.com/');
  if R.Ok then
    WriteLn(R.Summary.Text);

  R := F.ExtractUrl('https://books.toscrape.com/',
    '{"row_selector":"article.product_pod","fields":[{"name":"title","selector":"h3 a","attr":"title"},{"name":"price","selector":"p.price_color"}]}');
  WriteLn('rows=', R.RowCount);
finally
  F.Free;
end;
```

## Notes

- `TCollyResult.DataJson` carries the complete `data` object as JSON text for per-row inspection; scalar summary fields (`Status`, `TotalPages`, `RowCount`, `Count`, `UrlCount`, `PagesScanned`, `Blob`, etc.) are filled per API.
- `contacts` returns `external_links` as an array while crawl summaries use an integer; the Pascal JSON getters tolerate this mismatch and keep the raw `DataJson` for detailed parsing.
- Timeouts: info/health 15 s, fetch/extract 60 s, audit 120 s, robots 45 s, crawl 180 s, startup 60 s (`Colly.Types.pas`).
- Compile with `-Mdelphi` under FPC; add `clients\pascal`, `clients\pascal\lf` plus a folder holding Z core units to the unit search path.
- Delphi: add `clients\pascal` and `clients\pascal\lf` to the unit search path; `Colly.Blob.pas` uses Winapi mapping APIs.