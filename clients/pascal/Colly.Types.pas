unit Colly.Types;
{ ============================================================================
  Colly.Types - value types shared by every unit of the zColly-LF Pascal
  interface (App "Colly", endpoint ipc:colly, protocol v1, gocolly/colly backend).
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes,
  Z.Core, Z.PascalStrings, Z.UPascalStrings;

const
  COLLY_DEFAULT_ENDPOINT   = 'ipc:colly';
  COLLY_SERVICE_APP_NAME   = 'Colly';
  COLLY_PROTOCOL_VERSION   = 1;
  COLLY_SERVICE_VERSION    = '0.1.0';

  COLLY_API_INFO     = 'colly.info';
  COLLY_API_HEALTH   = 'colly.health';
  COLLY_API_PING     = 'colly.ping';
  COLLY_API_FETCH    = 'colly.fetch';
  COLLY_API_CRAWL    = 'colly.crawl';
  COLLY_API_EXTRACT  = 'colly.extract';
  COLLY_API_LINKS    = 'colly.links';
  COLLY_API_AUDIT    = 'colly.audit';
  COLLY_API_ROBOTS   = 'colly.robots';
  COLLY_API_SITEMAP  = 'colly.sitemap';
  COLLY_API_CONTACTS = 'colly.contacts';
  COLLY_API_BYE      = 'colly.bye';
  COLLY_API_SHUTDOWN = 'colly.shutdown';

  COLLY_TIMEOUT_FAST_MS     = 15000;
  COLLY_TIMEOUT_INFO_MS     = 15000;
  COLLY_TIMEOUT_FETCH_MS    = 60000;
  COLLY_TIMEOUT_EXTRACT_MS  = 60000;
  COLLY_TIMEOUT_AUDIT_MS    = 120000;
  COLLY_TIMEOUT_ROBOTS_MS   = 45000;
  COLLY_TIMEOUT_CRAWL_MS    = 180000;
  COLLY_TIMEOUT_STARTUP_MS  = 60000;

  COLLY_EXIT_NOT_READY = 3;

type
  TCollyBlobRef = record
    Present: Boolean;
    Path: TPascalString;
    Name: TPascalString;
    Mime: TPascalString;
    Sha256: TPascalString;
    Size: Int64;
    function Summary: TPascalString;
  end;

  TCollyServiceInfo = record
    Ok: Boolean;
    Service: TPascalString;
    Version: TPascalString;
    App: TPascalString;
    Endpoint: TPascalString;
    Backend: TPascalString;
    BackendVersion: TPascalString;
    WorkerExe: TPascalString;
    WorkerAvailable: Boolean;
    MaxParallel: Integer;
    Clients: Integer;
    ErrorCode: TPascalString;
    ErrorMessage: TPascalString;
    RawJSON: TPascalString;
    function Summary: TPascalString;
  end;

  TCollyHealth = record
    Ok: Boolean;
    Status: TPascalString;
    BackendReady: Boolean;
    ActiveJobs: Integer;
    JobsTotal: Integer;
    JobsOk: Integer;
    JobsFailed: Integer;
    UptimeS: Double;
    ErrorCode: TPascalString;
    ErrorMessage: TPascalString;
    RawJSON: TPascalString;
    function Summary: TPascalString;
  end;

  { Universal result for every colly.* crawling API.  DataJson keeps the whole
    data object as JSON text; the scalar fields below are conveniences. }
  TCollyResult = record
    Ok: Boolean;
    Api: TPascalString;
    Url: TPascalString;
    FinalUrl: TPascalString;
    Title: TPascalString;
    Text: TPascalString;
    Xml: TPascalString;
    Content: TPascalString;
    DataJson: TPascalString;
    Status: Integer;
    LinksCount: Integer;
    TotalPages: Integer;
    PagesOK: Integer;
    PagesError: Integer;
    TotalLinks: Integer;
    InternalLinks: Integer;
    ExternalLinks: Integer;
    RowCount: Integer;
    Count: Integer;
    OKCount: Integer;
    ErrorCount: Integer;
    UrlCount: Integer;
    PagesScanned: Integer;
    Found: Boolean;
    Blob: TCollyBlobRef;
    ElapsedMs: Double;
    WallMs: Double;
    JobId: TPascalString;
    ErrorCode: TPascalString;
    ErrorMessage: TPascalString;
    RawJSON: TPascalString;
    function Summary: TPascalString;
  end;

implementation

function TCollyBlobRef.Summary: TPascalString;
begin
  if not Present then
    Result := 'no blob'
  else
    Result := Format('blob %s (%d bytes, %s)', [Name.Text, Size, Mime.Text]);
end;

function TCollyServiceInfo.Summary: TPascalString;
begin
  if not Ok then
    Result := 'error ' + ErrorCode + ': ' + ErrorMessage
  else
    Result := Format('%s %s (App %s, endpoint %s, backend %s %s)', [Service.Text, Version.Text, App.Text, Endpoint.Text, Backend.Text, BackendVersion.Text]);
end;

function TCollyHealth.Summary: TPascalString;
begin
  if not Ok then
    Result := 'error ' + ErrorCode + ': ' + ErrorMessage
  else
    Result := Format('status=%s ready=%s jobs=%d ok=%d failed=%d uptime=%.0fs', [Status.Text, BoolToStr(BackendReady, True), JobsTotal, JobsOk, JobsFailed, UptimeS]);
end;

function TCollyResult.Summary: TPascalString;
begin
  if not Ok then
    Result := 'error ' + ErrorCode + ': ' + ErrorMessage
  else if Api = COLLY_API_FETCH then
    Result := Format('GET %d %s | links=%d text=%d chars', [Status, Title.Text, LinksCount, Length(Text.Text)])
  else if (Api = COLLY_API_CRAWL) or (Api = COLLY_API_LINKS) then
    Result := Format('pages=%d ok=%d err=%d links=%d (internal %d / external %d)', [TotalPages, PagesOK, PagesError, TotalLinks, InternalLinks, ExternalLinks])
  else if Api = COLLY_API_EXTRACT then
    Result := Format('rows=%d | %s', [RowCount, Title.Text])
  else if Api = COLLY_API_AUDIT then
    Result := Format('urls=%d ok=%d error=%d', [Count, OKCount, ErrorCount])
  else if Api = COLLY_API_ROBOTS then
    Result := Format('robots HTTP %d found=%s %s', [Status, BoolToStr(Found, True), Url.Text])
  else if Api = COLLY_API_SITEMAP then
    Result := Format('sitemap urls=%d xml=%d bytes', [UrlCount, Length(Xml.Text)])
  else if Api = COLLY_API_CONTACTS then
    Result := Format('pages scanned=%d', [PagesScanned])
  else
    Result := Format('%s ok status=%d pages=%d rows=%d urls=%d', [Api.Text, Status, TotalPages, RowCount, Count]);
  if Blob.Present then
    Result := Result + ' | ' + Blob.Summary;
  Result := Result + Format(' (%.0f ms)', [ElapsedMs]);
end;

end.