unit Colly.Facade;
{ ============================================================================
  Colly.Facade - the smallest entry point for Pascal callers of zColly-LF.

      F := TCollyFacade.Create(ExeDir, COLLY_DEFAULT_ENDPOINT, True);
      try
        if not F.EnsureService then ...
        R := F.FetchUrl('https://books.toscrape.com/');
      finally
        F.Free;
      end;
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes,
  Z.Core, Z.PascalStrings, Z.UPascalStrings,
  Colly.Types, Colly.Json, Colly.Protocol, Colly.Client, Colly.Service.Manager;

type
  TCollyFacade = class(TCore_Object)
  private
    FBaseDir: string;
    FEndpoint: string;
    FAutoStart: Boolean;
    FClient: TCollyClient;
    FManager: TCollyServiceManager;
    FLastMessage: TPascalString;
    FServiceEnsured: Boolean;
    function GetLastMessage: TPascalString;
    function EnsureChecked(out R: TCollyResult; const Api: string): Boolean;
  public
    constructor Create(const BaseDir: string = ''; const Endpoint: string = COLLY_DEFAULT_ENDPOINT;
      AutoStart: Boolean = True);
    destructor Destroy; override;
    function EnsureService: Boolean;
    function ServiceAlive: Boolean;
    function Info: TCollyServiceInfo;
    function Health: TCollyHealth;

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
    function StopService: Boolean;

    property Endpoint: string read FEndpoint;
    property Client: TCollyClient read FClient;
    property Manager: TCollyServiceManager read FManager;
    property LastMessage: TPascalString read GetLastMessage;
  end;

implementation

constructor TCollyFacade.Create(const BaseDir, Endpoint: string; AutoStart: Boolean);
begin
  inherited Create;
  if BaseDir <> '' then FBaseDir := BaseDir else FBaseDir := CollyExeDir;
  FEndpoint := Endpoint;
  FAutoStart := AutoStart;
  FLastMessage := '';
  FServiceEnsured := False;
  FClient := TCollyClient.Create(FEndpoint, COLLY_SERVICE_APP_NAME);
  FManager := nil;
end;

destructor TCollyFacade.Destroy;
begin
  if FClient <> nil then DisposeObject(FClient);
  if FManager <> nil then DisposeObject(FManager);
  inherited Destroy;
end;

function TCollyFacade.GetLastMessage: TPascalString;
begin
  if FLastMessage <> '' then Result := FLastMessage
  else if FClient <> nil then Result := FClient.LastError
  else Result := '';
end;

function TCollyFacade.ServiceAlive: Boolean;
begin
  Result := (FClient <> nil) and FClient.ServicePresent(8000);
end;

function TCollyFacade.EnsureService: Boolean;
var
  cfg: TCollyServiceConfig;
  msg: TPascalString;
begin
  if FServiceEnsured then Exit(True);
  if ServiceAlive then
    begin
      FServiceEnsured := True;
      FLastMessage := 'zColly-LF service already running at ' + FEndpoint;
      Exit(True);
    end;
  if not FAutoStart then
    begin
      FLastMessage := 'zColly-LF service is not answering at ' + FEndpoint + ' (auto-start disabled)';
      Exit(False);
    end;
  cfg := CollyDefaultServiceConfig(FBaseDir, FEndpoint, '');
  FManager := TCollyServiceManager.Create(cfg);
  if not FManager.EnsureRunning(msg) then
    begin
      FLastMessage := msg;
      Exit(False);
    end;
  FLastMessage := msg;
  FServiceEnsured := True;
  Result := True;
end;

function TCollyFacade.Info: TCollyServiceInfo;
begin
  if not EnsureService then
    begin
      FillChar(Result, SizeOf(Result), 0);
      Result.Ok := False; Result.ErrorCode := 'SERVICE_NOT_READY'; Result.ErrorMessage := FLastMessage;
      Exit;
    end;
  Result := FClient.Info(COLLY_TIMEOUT_INFO_MS);
end;

function TCollyFacade.Health: TCollyHealth;
begin
  if not EnsureService then
    begin
      FillChar(Result, SizeOf(Result), 0);
      Result.Ok := False; Result.ErrorCode := 'SERVICE_NOT_READY'; Result.ErrorMessage := FLastMessage;
      Exit;
    end;
  Result := FClient.Health(COLLY_TIMEOUT_INFO_MS);
end;

function TCollyFacade.EnsureChecked(out R: TCollyResult; const Api: string): Boolean;
begin
  FillChar(R, SizeOf(R), 0);
  R.Api := Api;
  Result := EnsureService;
  if not Result then
    begin
      R.Ok := False; R.ErrorCode := 'SERVICE_NOT_READY'; R.ErrorMessage := FLastMessage;
    end;
end;

function TCollyFacade.CallApi(const Api: string; const ParamsJson: TPascalString; TimeoutMs: UInt64): TCollyResult;
begin
  if not EnsureChecked(Result, Api) then Exit;
  Result := FClient.CallApi(Api, ParamsJson, TimeoutMs);
end;

function TCollyFacade.Fetch(const ParamsJson: TPascalString): TCollyResult;
begin
  Result := CallApi(COLLY_API_FETCH, ParamsJson, COLLY_TIMEOUT_FETCH_MS);
end;

function TCollyFacade.FetchUrl(const Url: string): TCollyResult;
begin
  Result := Fetch(CollyBuildUrlParams(Url));
end;

function TCollyFacade.Crawl(const ParamsJson: TPascalString): TCollyResult;
begin
  Result := CallApi(COLLY_API_CRAWL, ParamsJson, COLLY_TIMEOUT_CRAWL_MS);
end;

function TCollyFacade.CrawlUrl(const Url: string; MaxDepth, MaxPages: Integer): TCollyResult;
begin
  Result := Crawl(CollyBuildCrawlParams(Url, MaxDepth, MaxPages, False));
end;

function TCollyFacade.Extract(const ParamsJson: TPascalString): TCollyResult;
begin
  Result := CallApi(COLLY_API_EXTRACT, ParamsJson, COLLY_TIMEOUT_EXTRACT_MS);
end;

function TCollyFacade.ExtractUrl(const Url: string; const RulesJson: TPascalString): TCollyResult;
begin
  Result := Extract(CollyBuildExtractParams(Url, RulesJson));
end;

function TCollyFacade.Links(const ParamsJson: TPascalString): TCollyResult;
begin
  Result := CallApi(COLLY_API_LINKS, ParamsJson, COLLY_TIMEOUT_CRAWL_MS);
end;

function TCollyFacade.LinksUrl(const Url: string; MaxDepth, MaxPages: Integer): TCollyResult;
begin
  Result := Links(CollyBuildCrawlParams(Url, MaxDepth, MaxPages, False));
end;

function TCollyFacade.Audit(const ParamsJson: TPascalString): TCollyResult;
begin
  Result := CallApi(COLLY_API_AUDIT, ParamsJson, COLLY_TIMEOUT_AUDIT_MS);
end;

function TCollyFacade.AuditUrls(const Urls: array of string): TCollyResult;
begin
  Result := Audit(CollyBuildAuditParams(Urls));
end;

function TCollyFacade.Robots(const ParamsJson: TPascalString): TCollyResult;
begin
  Result := CallApi(COLLY_API_ROBOTS, ParamsJson, COLLY_TIMEOUT_ROBOTS_MS);
end;

function TCollyFacade.RobotsUrl(const Url: string): TCollyResult;
begin
  Result := Robots(CollyBuildUrlParams(Url));
end;

function TCollyFacade.Sitemap(const ParamsJson: TPascalString): TCollyResult;
begin
  Result := CallApi(COLLY_API_SITEMAP, ParamsJson, COLLY_TIMEOUT_CRAWL_MS);
end;

function TCollyFacade.SitemapUrl(const Url: string; MaxDepth, MaxPages: Integer): TCollyResult;
begin
  Result := Sitemap(CollyBuildCrawlParams(Url, MaxDepth, MaxPages, False));
end;

function TCollyFacade.Contacts(const ParamsJson: TPascalString): TCollyResult;
begin
  Result := CallApi(COLLY_API_CONTACTS, ParamsJson, COLLY_TIMEOUT_CRAWL_MS);
end;

function TCollyFacade.ContactsUrl(const Url: string; MaxDepth, MaxPages: Integer): TCollyResult;
begin
  Result := Contacts(CollyBuildCrawlParams(Url, MaxDepth, MaxPages, False));
end;

function TCollyFacade.StopService: Boolean;
begin
  Result := False;
  if FManager <> nil then Result := FManager.StopService(15000)
  else if FClient <> nil then Result := FClient.Shutdown;
end;

end.