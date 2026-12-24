program zColly_AllInOne;
{ ============================================================================
  _1528_zColly_AllInOne - console workbench for zColly-LF (gocolly/colly backend).
  Runs all 8 worker modes plus protocol/error checks against the live service.

  Usage: zColly_AllInOne.exe [--json=<out.json>] [--log=<run.log>]
         [--endpoint=ipc:colly] [--base=<repo dir>] [--no-start]
  ============================================================================ }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes,
  Z.Core, Z.PascalStrings, Z.UPascalStrings,
  Colly.Types, Colly.Facade;

const
  BOOKS_URL = 'https://books.toscrape.com/';
  QUOTES_URL = 'https://quotes.toscrape.com/';
  PYTHON_URL = 'https://www.python.org/';
  BAD_URL = 'https://books.toscrape.com/this-page-does-not-exist-404';
  BOOKS_RULES = '{"row_selector":"article.product_pod","fields":[{"name":"title","selector":"h3 a","attr":"title"},{"name":"price","selector":"p.price_color"},{"name":"availability","selector":"p.instock.availability"},{"name":"link","selector":"h3 a","attr":"href"}]}';
  QUOTE_RULES = '{"row_selector":"div.quote","fields":[{"name":"text","selector":"span.text"},{"name":"author","selector":"small.author"},{"name":"tags","selector":"a.tag","all":true}]}';

var
  GPass, GTotal: Integer;
  GLog: TStringList;
  GJsonPath, GLogPath: string;

function Opt(const Name, Def: string): string;
var i: Integer; a, p: string;
begin
  Result := Def; p := '--' + LowerCase(Name) + '=';
  for i := 1 to ParamCount do
  begin
    a := ParamStr(i);
    if LowerCase(a) = '--' + LowerCase(Name) then Result := '1'
    else if Copy(LowerCase(a), 1, Length(p)) = p then Result := Copy(a, Length(p) + 1, MaxInt);
  end;
end;

function Flag(const Name: string): Boolean;
var i: Integer;
begin
  Result := False;
  for i := 1 to ParamCount do
    if LowerCase(ParamStr(i)) = '--' + LowerCase(Name) then Exit(True);
end;

procedure WriteUtf8(const Path, Content: string);
var fs: TFileStream; b: TBytes;
begin
  if Path = '' then Exit;
  fs := TFileStream.Create(Path, fmCreate);
  try
    b := TEncoding.UTF8.GetBytes(Content);
    if Length(b) > 0 then fs.WriteBuffer(b[0], Length(b));
  finally
    fs.Free;
  end;
end;

procedure Check(const Name: string; Cond: Boolean; const Detail: string);
begin
  Inc(GTotal);
  if Cond then Inc(GPass);
  if Cond then WriteLn(Format('[PASS] %s | %s', [Name, Detail]))
  else WriteLn(Format('[FAIL] %s | %s', [Name, Detail]));
  GLog.Add(Format('[%s] %s | %s', [BoolToStr(Cond, 'PASS', 'FAIL'), Name, Detail]));
end;

var
  F: TCollyFacade;
  Info: TCollyServiceInfo;
  H: TCollyHealth;
  R: TCollyResult;
  Base, Detail: string;
begin
  ExitCode := 1;
  GLog := TStringList.Create;
  GPass := 0; GTotal := 0;
  GJsonPath := Opt('json', '');
  GLogPath := Opt('log', '');
  Base := Opt('base', '');
  if Base = '' then Base := ExtractFileDir(ExtractFileDir(ParamStr(0)));
  F := TCollyFacade.Create(Base, Opt('endpoint', COLLY_DEFAULT_ENDPOINT), not Flag('no-start'));
  try
    WriteLn('zColly-LF All-in-One | backend gocolly/colly | endpoint=' + F.Endpoint);
    if not F.EnsureService then
    begin
      WriteLn('SERVICE_NOT_READY: ' + F.LastMessage.Text);
      Exit;
    end;

    Info := F.Info;
    Check('info', Info.Ok and (Pos('gocolly/colly', Info.Backend.Text) > 0), Info.Summary.Text);

    H := F.Health;
    Check('health', H.Ok and H.BackendReady, H.Summary.Text);

    R := F.FetchUrl(BOOKS_URL);
    Check('fetch_books', R.Ok and (R.Status = 200) and (R.LinksCount > 0), R.Summary.Text);

    R := F.Fetch('{"url":"' + QUOTES_URL + '","save_blob":true}');
    Check('fetch_blob', R.Ok and R.Blob.Present and (R.Blob.Size > 0), R.Summary.Text);

    R := F.ExtractUrl(BOOKS_URL, BOOKS_RULES);
    Check('extract_books', R.Ok and (R.RowCount = 20), R.Summary.Text);

    R := F.ExtractUrl(QUOTES_URL, QUOTE_RULES);
    Check('extract_quotes', R.Ok and (R.RowCount = 10), R.Summary.Text);

    R := F.CrawlUrl(QUOTES_URL, 1, 3);
    Check('crawl_quotes', R.Ok and (R.TotalPages > 0) and (R.TotalLinks > 0), R.Summary.Text);

    R := F.LinksUrl(QUOTES_URL, 1, 3);
    Check('links_quotes', R.Ok and (R.TotalLinks > 0), R.Summary.Text);

    R := F.AuditUrls([BOOKS_URL, QUOTES_URL, BAD_URL]);
    Check('audit_urls', R.Ok and (R.Count = 3) and (R.OKCount = 2) and (R.ErrorCount = 1), R.Summary.Text);

    R := F.RobotsUrl(PYTHON_URL);
    Check('robots_python', R.Ok and R.Found, R.Summary.Text);

    R := F.SitemapUrl(QUOTES_URL, 1, 3);
    Check('sitemap_quotes', R.Ok and (R.UrlCount > 0) and (Pos('<urlset', R.Xml.Text) > 0), R.Summary.Text);

    R := F.ContactsUrl(PYTHON_URL, 1, 4);
    Check('contacts_python', R.Ok and (R.PagesScanned > 0), R.Summary.Text);

    R := F.FetchUrl('not-a-valid-url');
    Check('error_invalid_url', (not R.Ok) and (R.ErrorCode = 'INVALID_URL'), 'code=' + R.ErrorCode.Text + ' ' + R.ErrorMessage.Text);

    WriteLn(Format('CLI_ALL %d/%d', [GPass, GTotal]));
    if (GTotal > 0) and (GPass = GTotal) then
    begin
      WriteLn('CLI_ALL_OK');
      ExitCode := 0;
    end
    else
      WriteLn('CLI_ALL_FAILED');
    GLog.Add(Format('CLI_ALL %d/%d', [GPass, GTotal]));
    if GJsonPath <> '' then
    begin
      Detail := '{"ok":' + BoolToStr(GPass = GTotal, 'true', 'false') + ',"passed":' +
        IntToStr(GPass) + ',"total":' + IntToStr(GTotal) + ',"backend":"gocolly/colly v2.3.0"}';
      WriteUtf8(GJsonPath, Detail);
    end;
    if GLogPath <> '' then GLog.SaveToFile(GLogPath);
  finally
    F.Free;
    GLog.Free;
  end;
end.