unit Colly.Protocol;
{ ============================================================================
  Colly.Protocol - JSON request builders and response parsers for zColly-LF.
  Envelope v1 uses ok/v/api/data/meta fields; errors carry code/message/detail.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib,
  Colly.Types, Colly.Json;

function CollyJsonEscape(const S: string): string;
function CollyQuote(const S: string): TPascalString;
function CollyBuildParamsRequest(const ParamsJson: TPascalString; Seq: Integer = 0): TZ_JsonObject;
function CollyBuildUrlParams(const Url: string): TPascalString;
function CollyBuildUrlParamsEx(const Url: string; const ExtraJsonPairs: string = ''): TPascalString;
function CollyBuildExtractParams(const Url: string; const RulesJson: TPascalString): TPascalString;
function CollyBuildCrawlParams(const Url: string; MaxDepth, MaxPages: Integer; SaveBlob: Boolean = False): TPascalString;
function CollyBuildAuditParams(const Urls: array of string): TPascalString;

function CollyEnvelopeOk(root: TZ_JsonObject): Boolean;
procedure CollyReadError(root: TZ_JsonObject; out Code, Msg: TPascalString);
procedure CollyParseBlob(obj: TZ_JsonObject; out Blob: TCollyBlobRef);
function CollyParseInfo(root: TZ_JsonObject; const Raw: TPascalString): TCollyServiceInfo;
function CollyParseHealth(root: TZ_JsonObject; const Raw: TPascalString): TCollyHealth;
function CollyParseResult(const Api: string; root: TZ_JsonObject; WallMs: Double; const Raw: TPascalString): TCollyResult;

implementation

function CollyJsonEscape(const S: string): string;
begin
  Result := StringReplace(S, '\', '\\', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '\"', [rfReplaceAll]);
  Result := StringReplace(Result, #13, '\r', [rfReplaceAll]);
  Result := StringReplace(Result, #10, '\n', [rfReplaceAll]);
  Result := StringReplace(Result, #9, '\t', [rfReplaceAll]);
end;

function CollyQuote(const S: string): TPascalString;
begin
  Result := TPascalString('"' + CollyJsonEscape(S) + '"');
end;

function CollyBuildParamsRequest(const ParamsJson: TPascalString; Seq: Integer): TZ_JsonObject;
begin
  Result := TZ_JsonObject.Create;
  try
    if (ParamsJson <> '') and (Trim(ParamsJson.Text) <> '') then
      Result.ParseText(ParamsJson.Text, True);
  except
    { leave empty object; server will report BAD_REQUEST }
  end;
  Result.I['v'] := COLLY_PROTOCOL_VERSION;
  Result.I['seq'] := Seq;
end;

function CollyBuildUrlParams(const Url: string): TPascalString;
begin
  Result := TPascalString('{"url":"' + CollyJsonEscape(Url) + '"}');
end;

function CollyBuildUrlParamsEx(const Url: string; const ExtraJsonPairs: string): TPascalString;
var
  s: string;
begin
  s := '{"url":"' + CollyJsonEscape(Url) + '"';
  if Trim(ExtraJsonPairs) <> '' then
    s := s + ',' + ExtraJsonPairs;
  s := s + '}';
  Result := TPascalString(s);
end;

function CollyBuildExtractParams(const Url: string; const RulesJson: TPascalString): TPascalString;
begin
  Result := TPascalString('{"url":"' + CollyJsonEscape(Url) + '","rules":' + RulesJson.Text + '}');
end;

function CollyBuildCrawlParams(const Url: string; MaxDepth, MaxPages: Integer; SaveBlob: Boolean): TPascalString;
var
  s: string;
begin
  s := '{"url":"' + CollyJsonEscape(Url) + '","max_depth":' + IntToStr(MaxDepth) +
       ',"max_pages":' + IntToStr(MaxPages) + ',"delay_ms":20,"parallelism":2';
  if SaveBlob then
    s := s + ',"save_blob":true';
  s := s + '}';
  Result := TPascalString(s);
end;

function CollyBuildAuditParams(const Urls: array of string): TPascalString;
var
  i: Integer;
  s: string;
begin
  s := '{"urls":[';
  for i := Low(Urls) to High(Urls) do
    begin
      if i > Low(Urls) then
        s := s + ',';
      s := s + '"' + CollyJsonEscape(Urls[i]) + '"';
    end;
  s := s + ']}';
  Result := TPascalString(s);
end;

function CollyEnvelopeOk(root: TZ_JsonObject): Boolean;
begin
  Result := (root <> nil) and CollyGetB(root, 'ok', False);
end;

procedure CollyReadError(root: TZ_JsonObject; out Code, Msg: TPascalString);
var
  err: TZ_JsonObject;
  detail: TPascalString;
begin
  Code := '';
  Msg := '';
  if root = nil then
    Exit;
  err := CollyObj(root, 'error');
  if err <> nil then
    begin
      Code := CollyGetS(err, 'code');
      Msg := CollyGetS(err, 'message');
      detail := CollyGetS(err, 'detail');
      if detail <> '' then
        Msg := Msg + ' [' + Copy(detail.Text, 1, 400) + ']';
    end
  else
    Msg := CollyGetS(root, 'message');
end;

procedure CollyParseBlob(obj: TZ_JsonObject; out Blob: TCollyBlobRef);
var
  b: TZ_JsonObject;
begin
  Blob.Present := False;
  Blob.Path := '';
  Blob.Name := '';
  Blob.Mime := '';
  Blob.Sha256 := '';
  Blob.Size := 0;
  if obj = nil then
    Exit;
  b := CollyObj(obj, 'blob');
  if b = nil then
    Exit;
  Blob.Path := CollyGetS(b, 'path');
  Blob.Name := CollyGetS(b, 'name');
  Blob.Mime := CollyGetS(b, 'mime');
  Blob.Sha256 := CollyGetS(b, 'sha256');
  Blob.Size := CollyGetI64(b, 'size', 0);
  Blob.Present := Blob.Path <> '';
end;

function CollyParseInfo(root: TZ_JsonObject; const Raw: TPascalString): TCollyServiceInfo;
var
  data: TZ_JsonObject;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.RawJSON := Raw;
  if root = nil then
    begin
      Result.ErrorCode := 'NO_RESPONSE';
      Result.ErrorMessage := Raw;
      Exit;
    end;
  Result.Ok := CollyEnvelopeOk(root);
  if not Result.Ok then
    begin
      CollyReadError(root, Result.ErrorCode, Result.ErrorMessage);
      Exit;
    end;
  data := CollyObj(root, 'data');
  Result.Service := CollyGetS(data, 'service');
  Result.Version := CollyGetS(data, 'version');
  Result.App := CollyGetS(data, 'app');
  Result.Endpoint := CollyGetS(data, 'endpoint');
  Result.Backend := CollyGetS(data, 'backend');
  Result.BackendVersion := CollyGetS(data, 'backend_version');
  Result.WorkerExe := CollyGetS(data, 'worker_exe');
  Result.WorkerAvailable := CollyGetB(data, 'worker_available', False);
  Result.MaxParallel := CollyGetI(data, 'max_parallel', 0);
  Result.Clients := CollyGetI(data, 'clients', 0);
end;

function CollyParseHealth(root: TZ_JsonObject; const Raw: TPascalString): TCollyHealth;
var
  data: TZ_JsonObject;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.RawJSON := Raw;
  if root = nil then
    begin
      Result.ErrorCode := 'NO_RESPONSE';
      Result.ErrorMessage := Raw;
      Exit;
    end;
  Result.Ok := CollyEnvelopeOk(root);
  if not Result.Ok then
    begin
      CollyReadError(root, Result.ErrorCode, Result.ErrorMessage);
      Exit;
    end;
  data := CollyObj(root, 'data');
  Result.Status := CollyGetS(data, 'status');
  Result.BackendReady := CollyGetB(data, 'backend_ready', False);
  Result.ActiveJobs := CollyGetI(data, 'active_jobs', 0);
  Result.JobsTotal := CollyGetI(data, 'jobs_total', 0);
  Result.JobsOk := CollyGetI(data, 'jobs_ok', 0);
  Result.JobsFailed := CollyGetI(data, 'jobs_failed', 0);
  Result.UptimeS := CollyGetF(data, 'uptime_s', 0);
end;

function CollyParseResult(const Api: string; root: TZ_JsonObject; WallMs: Double; const Raw: TPascalString): TCollyResult;
var
  data, b: TZ_JsonObject;
  js: TZ_JsonString;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Api := Api;
  Result.RawJSON := Raw;
  Result.WallMs := WallMs;
  if root = nil then
    begin
      Result.ErrorCode := 'NO_RESPONSE';
      Result.ErrorMessage := Raw;
      Exit;
    end;
  Result.Ok := CollyEnvelopeOk(root);
  if not Result.Ok then
    begin
      CollyReadError(root, Result.ErrorCode, Result.ErrorMessage);
      Exit;
    end;
  data := CollyObj(root, 'data');
  if data = nil then
    Exit;
  try
    js := data.ToJSONString(False);
    Result.DataJson := TPascalString(js.Text);
  except
    Result.DataJson := Raw;
  end;
  Result.JobId := CollyGetS(data, 'job_id');
  Result.ElapsedMs := CollyGetF(data, 'elapsed_ms', 0);
  Result.Status := CollyGetI(data, 'status', 0);
  Result.Url := CollyGetS(data, 'url');
  Result.FinalUrl := CollyGetS(data, 'final_url');
  Result.Title := CollyGetS(data, 'title');
  Result.Text := CollyGetS(data, 'text');
  Result.Xml := CollyGetS(data, 'xml');
  Result.Content := CollyGetS(data, 'content');
  Result.LinksCount := CollyGetI(data, 'links_count', 0);
  Result.TotalPages := CollyGetI(data, 'total_pages', 0);
  Result.PagesOK := CollyGetI(data, 'pages_ok', 0);
  Result.PagesError := CollyGetI(data, 'pages_error', 0);
  Result.TotalLinks := CollyGetI(data, 'total_links', 0);
  Result.InternalLinks := CollyGetI(data, 'internal_links', 0);
  Result.ExternalLinks := CollyGetI(data, 'external_links', 0);
  Result.RowCount := CollyGetI(data, 'row_count', 0);
  Result.Count := CollyGetI(data, 'count', 0);
  Result.OKCount := CollyGetI(data, 'ok_count', 0);
  Result.ErrorCount := CollyGetI(data, 'error_count', 0);
  Result.UrlCount := CollyGetI(data, 'url_count', 0);
  Result.PagesScanned := CollyGetI(data, 'pages_scanned', 0);
  Result.Found := CollyGetB(data, 'found', False);
  CollyParseBlob(data, Result.Blob);
  b := nil; { reserved }
end;

end.