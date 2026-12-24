unit Colly.Client;
{ ============================================================================
  Colly.Client - the Pascal side of the zColly-LF crawling / extraction /
  site-audit service (App "Colly", endpoint ipc:colly).

      Client := TCollyClient.Create(COLLY_DEFAULT_ENDPOINT, COLLY_SERVICE_APP_NAME);
      try
        if Client.Connect then
          R := Client.FetchUrl('https://books.toscrape.com/');
      finally
        Client.Free;
      end;

  Transport mirrors the other *-LF bridges: process-wide ref-counted LingoFuse
  mesh, serialising critical section, UTF-8 JSON text through string-bytes handles.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes, SyncObjs,
  {$IFDEF MSWINDOWS}
  {$IFDEF FPC}Windows{$ELSE}Winapi.Windows{$ENDIF},
  {$ENDIF}
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib, Z.ListEngine,
  lingofuse_import, lingofuse_helper,
  Colly.Types, Colly.Json, Colly.Protocol;

type
  TCollyClient = class(TCore_Object)
  private
    FEndpoint: string;
    FServiceApp: string;
    FLock: TCritical;
    FConnected: Boolean;
    FPreparedAttempt: Boolean;
    FQuiet: Boolean;
    FWarm: Boolean;
    FSeq: Integer;
    FLastError: TPascalString;
    FLastRaw: TPascalString;
    FCallCount: Integer;
    FTimeoutCount: Integer;
    function NextSeq: Integer;
    function CallBytes(const Api: string; const ReqBytes: TBytes; TimeoutMs: UInt64): TPascalString;
  public
    constructor Create(const Endpoint: string = COLLY_DEFAULT_ENDPOINT;
      const ServiceApp: string = COLLY_SERVICE_APP_NAME);
    destructor Destroy; override;

    function Connect(SettleMs: Integer = 0): Boolean;
    procedure Sync;
    procedure Disconnect;
    function WaitForApi(const ApiName: string; TimeoutMs: Integer = 15000): Boolean;
    function ServicePresent(TimeoutMs: Integer = 800): Boolean;
    function Ping(TimeoutMs: UInt64 = COLLY_TIMEOUT_INFO_MS): Boolean;

    function CallRaw(const Api: string; Request: TZ_JsonObject;
      TimeoutMs: UInt64 = COLLY_TIMEOUT_FETCH_MS): TPascalString;
    function CallRawText(const Api: string; const RequestJson: TPascalString;
      TimeoutMs: UInt64 = COLLY_TIMEOUT_FETCH_MS): TPascalString;
    function CallRawParams(const Api: string; const ParamsJson: TPascalString;
      TimeoutMs: UInt64 = COLLY_TIMEOUT_FETCH_MS): TPascalString;

    function Info(TimeoutMs: UInt64 = COLLY_TIMEOUT_INFO_MS): TCollyServiceInfo;
    function Health(TimeoutMs: UInt64 = COLLY_TIMEOUT_INFO_MS): TCollyHealth;

    { Generic call: returns the full universal result plus DataJson. }
    function CallApi(const Api: string; const ParamsJson: TPascalString;
      TimeoutMs: UInt64 = COLLY_TIMEOUT_FETCH_MS): TCollyResult;

    function Fetch(const ParamsJson: TPascalString): TCollyResult;
    function FetchUrl(const Url: string): TCollyResult;
    function Crawl(const ParamsJson: TPascalString): TCollyResult;
    function CrawlUrl(const Url: string; MaxDepth: Integer = 1; MaxPages: Integer = 12): TCollyResult;
    function Extract(const ParamsJson: TPascalString): TCollyResult;
    function ExtractUrl(const Url: string; const RulesJson: TPascalString): TCollyResult;
    function Links(const ParamsJson: TPascalString): TCollyResult;
    function LinksUrl(const Url: string; MaxDepth: Integer = 1; MaxPages: Integer = 12): TCollyResult;
    function Audit(const ParamsJson: TPascalString): TCollyResult;
    function AuditUrls(const Urls: array of string): TCollyResult;
    function Robots(const ParamsJson: TPascalString): TCollyResult;
    function RobotsUrl(const Url: string): TCollyResult;
    function Sitemap(const ParamsJson: TPascalString): TCollyResult;
    function SitemapUrl(const Url: string; MaxDepth: Integer = 2; MaxPages: Integer = 20): TCollyResult;
    function Contacts(const ParamsJson: TPascalString): TCollyResult;
    function ContactsUrl(const Url: string; MaxDepth: Integer = 1; MaxPages: Integer = 8): TCollyResult;

    function Bye(const Reason: string = 'client done'; TimeoutMs: UInt64 = COLLY_TIMEOUT_FAST_MS): Boolean;
    function Shutdown: Boolean;

    property Connected: Boolean read FConnected;
    property Endpoint: string read FEndpoint;
    property ServiceApp: string read FServiceApp;
    property LastError: TPascalString read FLastError;
    property LastRaw: TPascalString read FLastRaw;
    property CallCount: Integer read FCallCount;
    property TimeoutCount: Integer read FTimeoutCount;
  end;

var
  CollyMeshPrepared: Boolean = False;
  CollyMeshRefCount: Integer = 0;

implementation

const
  COLLY_CONNECT_WAIT_MS = 5000;
  COLLY_WARM_RETRIES = 24;
  COLLY_WARM_RETRY_DELAY_MS = 250;

function NowMs64: UInt64;
begin
{$IFDEF MSWINDOWS}
  Result := UInt64(GetTickCount64);
{$ELSE}
  Result := UInt64(Trunc(Now * 86400000));
{$ENDIF}
end;

constructor TCollyClient.Create(const Endpoint, ServiceApp: string);
begin
  inherited Create;
  FEndpoint := Endpoint;
  FServiceApp := ServiceApp;
  FLock := TCritical.Create;
  FConnected := False;
  FPreparedAttempt := False;
  FQuiet := True;
  FWarm := True;
  FSeq := 0;
  FCallCount := 0;
  FTimeoutCount := 0;
end;

destructor TCollyClient.Destroy;
begin
  if FConnected or FPreparedAttempt then
    Disconnect;
  DisposeObject(FLock);
  inherited Destroy;
end;

function TCollyClient.NextSeq: Integer;
begin
  Inc(FSeq);
  Result := FSeq;
end;

function TCollyClient.Connect(SettleMs: Integer): Boolean;
var
  t0: UInt64;
begin
  FLock.Acquire;
  try
    if FConnected then
      Exit(True);
    if CollyMeshPrepared then
      begin
        Inc(CollyMeshRefCount);
        FConnected := True;
        FWarm := False;
        Exit(True);
      end;
    LF.Set_Opt_Quiet(FQuiet);
    LF.Set_Opt_Wait_Connection_ReadyOk(False);
    LF.Set_Opt_Wait_Connection_Timeout(COLLY_CONNECT_WAIT_MS);
    LF.ResetPrepare;
    FPreparedAttempt := True;
    if LF.PrepareClient(FEndpoint, nil) < 0 then
      begin
        FLastError := 'LF_PrepareClient rejected the address: ' + FEndpoint;
        FPreparedAttempt := False;
        Exit(False);
      end;
    if not LF.PrepareDone then
      begin
        FLastError := 'LF_PrepareDone failed (service not running?): ' + FEndpoint;
        try
          LF.ExitMainThread;
        except
        end;
        try
          LF.Shutdown;
        except
        end;
        FPreparedAttempt := False;
        Exit(False);
      end;
    CollyMeshPrepared := True;
    CollyMeshRefCount := 1;
    if SettleMs > 0 then
      begin
        t0 := NowMs64;
        while (NowMs64 - t0) < UInt64(SettleMs) do
          begin
            LF.Sync;
            Sleep(20);
          end;
      end;
    FConnected := True;
    FWarm := True;
    FLastError := '';
    Result := True;
  finally
    FLock.Release;
  end;
end;

procedure TCollyClient.Sync;
begin
  if FConnected then
    LF.Sync;
end;

procedure TCollyClient.Disconnect;
begin
  FLock.Acquire;
  try
    if FConnected or FPreparedAttempt then
      begin
        if CollyMeshRefCount > 1 then
          Dec(CollyMeshRefCount)
        else
          begin
            try
              LF.ExitMainThread;
              LF.Shutdown;
            except
            end;
            CollyMeshPrepared := False;
            CollyMeshRefCount := 0;
          end;
        FConnected := False;
        FPreparedAttempt := False;
        FWarm := True;
      end;
  finally
    FLock.Release;
  end;
end;

function SafeCheckApi(const AppName, ApiName: string): Boolean;
var
  a, b: AnsiString;
begin
  a := UTF8Encode(AppName);
  b := UTF8Encode(ApiName);
  Result := lingofuse_import.LF_CheckApi(pansichar(a), pansichar(b)) <> 0;
end;

function TCollyClient.WaitForApi(const ApiName: string; TimeoutMs: Integer): Boolean;
var
  t0: UInt64;
begin
  Result := False;
  if not Connect then
    Exit;
  t0 := NowMs64;
  repeat
    LF.Sync;
    if SafeCheckApi(FServiceApp, ApiName) then
      Exit(True);
    Sleep(50);
  until (NowMs64 - t0) >= UInt64(TimeoutMs);
end;

function TCollyClient.ServicePresent(TimeoutMs: Integer): Boolean;
var
  t0: UInt64;
begin
  Result := False;
  if not Connect then
    Exit;
  t0 := NowMs64;
  repeat
    LF.Sync;
    if SafeCheckApi(FServiceApp, COLLY_API_INFO) then
      Exit(True);
    Sleep(40);
  until (NowMs64 - t0) >= UInt64(TimeoutMs);
end;

function TCollyClient.Ping(TimeoutMs: UInt64): Boolean;
var
  r: TCollyServiceInfo;
begin
  r := Info(TimeoutMs);
  Result := r.Ok;
end;

function TCollyClient.CallBytes(const Api: string; const ReqBytes: TBytes;
  TimeoutMs: UInt64): TPascalString;
var
  hnd, res: LF.TDataHandle;
  resBytes: TBytes;
  attempt, attempts: Integer;
  isLeaving, gotIt: Boolean;
begin
  Result := '';
  if not Connect then
    Exit;

  isLeaving := SameText(Api, COLLY_API_SHUTDOWN);
  FLock.Acquire;
  try
    Inc(FCallCount);
    if FWarm and (not isLeaving) then
      attempts := COLLY_WARM_RETRIES
    else
      attempts := 1;
    gotIt := False;
    for attempt := 1 to attempts do
      begin
        if FWarm then
          LF.Sync;
        hnd := LF.TDataHandle.Create(Api);
        try
          hnd.WriteStringBytes(ReqBytes);
          res := LF.CallApp(FServiceApp, hnd, TimeoutMs);
          try
            if (res <> nil) and (res.Handle <> nil) then
              begin
                resBytes := res.ReadStringBytes();
                if Length(resBytes) > 0 then
                  begin
                    Result.Bytes := resBytes;
                    FLastRaw := Result;
                    FLastError := '';
                    gotIt := True;
                  end;
              end;
          finally
            if res <> nil then
              res.Free;
          end;
        finally
          hnd.Free;
        end;
        if gotIt then
          begin
            FWarm := False;
            Break;
          end;
        if attempt < attempts then
          Sleep(COLLY_WARM_RETRY_DELAY_MS);
      end;
    if not gotIt then
      begin
        Inc(FTimeoutCount);
        FLastError := 'call timed out or service vanished: ' + Api;
      end;
  finally
    FLock.Release;
  end;
end;

function TCollyClient.CallRawText(const Api: string; const RequestJson: TPascalString;
  TimeoutMs: UInt64): TPascalString;
begin
  Result := CallBytes(Api, RequestJson.Bytes, TimeoutMs);
end;

function TCollyClient.CallRaw(const Api: string; Request: TZ_JsonObject;
  TimeoutMs: UInt64): TPascalString;
begin
  Result := CallBytes(Api, CollyJsonBytes(Request), TimeoutMs);
end;

function TCollyClient.CallRawParams(const Api: string; const ParamsJson: TPascalString;
  TimeoutMs: UInt64): TPascalString;
var
  req: TZ_JsonObject;
begin
  req := CollyBuildParamsRequest(ParamsJson, NextSeq);
  try
    Result := CallRaw(Api, req, TimeoutMs);
  finally
    DisposeObject(req);
  end;
end;

function TCollyClient.Info(TimeoutMs: UInt64): TCollyServiceInfo;
var
  req: TZ_JsonObject;
  raw: TPascalString;
  root: TZ_JsonObject;
begin
  req := CollyNewObject;
  try
    raw := CallRaw(COLLY_API_INFO, req, TimeoutMs);
  finally
    DisposeObject(req);
  end;
  root := CollyParseText(raw);
  try
    Result := CollyParseInfo(root, raw);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TCollyClient.Health(TimeoutMs: UInt64): TCollyHealth;
var
  req: TZ_JsonObject;
  raw: TPascalString;
  root: TZ_JsonObject;
begin
  req := CollyNewObject;
  try
    raw := CallRaw(COLLY_API_HEALTH, req, TimeoutMs);
  finally
    DisposeObject(req);
  end;
  root := CollyParseText(raw);
  try
    Result := CollyParseHealth(root, raw);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TCollyClient.CallApi(const Api: string; const ParamsJson: TPascalString;
  TimeoutMs: UInt64): TCollyResult;
var
  req: TZ_JsonObject;
  raw: TPascalString;
  root: TZ_JsonObject;
  t0: UInt64;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Api := Api;
  t0 := NowMs64;
  req := CollyBuildParamsRequest(ParamsJson, NextSeq);
  try
    raw := CallRaw(Api, req, TimeoutMs);
  finally
    DisposeObject(req);
  end;
  if raw = '' then
    begin
      Result.RawJSON := '';
      Result.ErrorCode := 'NO_RESPONSE';
      Result.ErrorMessage := FLastError;
      Result.WallMs := Double(NowMs64 - t0);
      Exit;
    end;
  root := CollyParseText(raw);
  try
    Result := CollyParseResult(Api, root, Double(NowMs64 - t0), raw);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TCollyClient.Fetch(const ParamsJson: TPascalString): TCollyResult;
begin
  Result := CallApi(COLLY_API_FETCH, ParamsJson, COLLY_TIMEOUT_FETCH_MS);
end;

function TCollyClient.FetchUrl(const Url: string): TCollyResult;
begin
  Result := Fetch(CollyBuildUrlParams(Url));
end;

function TCollyClient.Crawl(const ParamsJson: TPascalString): TCollyResult;
begin
  Result := CallApi(COLLY_API_CRAWL, ParamsJson, COLLY_TIMEOUT_CRAWL_MS);
end;

function TCollyClient.CrawlUrl(const Url: string; MaxDepth, MaxPages: Integer): TCollyResult;
begin
  Result := Crawl(CollyBuildCrawlParams(Url, MaxDepth, MaxPages, False));
end;

function TCollyClient.Extract(const ParamsJson: TPascalString): TCollyResult;
begin
  Result := CallApi(COLLY_API_EXTRACT, ParamsJson, COLLY_TIMEOUT_EXTRACT_MS);
end;

function TCollyClient.ExtractUrl(const Url: string; const RulesJson: TPascalString): TCollyResult;
begin
  Result := Extract(CollyBuildExtractParams(Url, RulesJson));
end;

function TCollyClient.Links(const ParamsJson: TPascalString): TCollyResult;
begin
  Result := CallApi(COLLY_API_LINKS, ParamsJson, COLLY_TIMEOUT_CRAWL_MS);
end;

function TCollyClient.LinksUrl(const Url: string; MaxDepth, MaxPages: Integer): TCollyResult;
begin
  Result := Links(CollyBuildCrawlParams(Url, MaxDepth, MaxPages, False));
end;

function TCollyClient.Audit(const ParamsJson: TPascalString): TCollyResult;
begin
  Result := CallApi(COLLY_API_AUDIT, ParamsJson, COLLY_TIMEOUT_AUDIT_MS);
end;

function TCollyClient.AuditUrls(const Urls: array of string): TCollyResult;
begin
  Result := Audit(CollyBuildAuditParams(Urls));
end;

function TCollyClient.Robots(const ParamsJson: TPascalString): TCollyResult;
begin
  Result := CallApi(COLLY_API_ROBOTS, ParamsJson, COLLY_TIMEOUT_ROBOTS_MS);
end;

function TCollyClient.RobotsUrl(const Url: string): TCollyResult;
begin
  Result := Robots(CollyBuildUrlParams(Url));
end;

function TCollyClient.Sitemap(const ParamsJson: TPascalString): TCollyResult;
begin
  Result := CallApi(COLLY_API_SITEMAP, ParamsJson, COLLY_TIMEOUT_CRAWL_MS);
end;

function TCollyClient.SitemapUrl(const Url: string; MaxDepth, MaxPages: Integer): TCollyResult;
begin
  Result := Sitemap(CollyBuildCrawlParams(Url, MaxDepth, MaxPages, False));
end;

function TCollyClient.Contacts(const ParamsJson: TPascalString): TCollyResult;
begin
  Result := CallApi(COLLY_API_CONTACTS, ParamsJson, COLLY_TIMEOUT_CRAWL_MS);
end;

function TCollyClient.ContactsUrl(const Url: string; MaxDepth, MaxPages: Integer): TCollyResult;
begin
  Result := Contacts(CollyBuildCrawlParams(Url, MaxDepth, MaxPages, False));
end;

function TCollyClient.Bye(const Reason: string; TimeoutMs: UInt64): Boolean;
var
  r: TPascalString;
begin
  r := CallRawParams(COLLY_API_BYE, TPascalString('{"reason":' + CollyJsonEscape(Reason) + '}'), TimeoutMs);
  Result := Pos('"bye":true', r.Text) > 0;
end;

function TCollyClient.Shutdown: Boolean;
var
  r: TPascalString;
begin
  r := CallRawParams(COLLY_API_SHUTDOWN, '{"reason":"pascal client"}', COLLY_TIMEOUT_FAST_MS);
  Result := Pos('"accepted":true', r.Text) > 0;
end;

end.