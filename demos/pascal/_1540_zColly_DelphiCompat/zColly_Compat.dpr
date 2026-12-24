program zColly_Compat;
{ ============================================================================
  zColly_Compat - lightweight Delphi compatibility demo for zColly-LF.
  Representative flow: ensure service -> Info -> Health -> Fetch ->
  Extract(books/quotes) -> Audit -> Robots -> Sitemap -> Contacts -> error.
  Lazarus/FPC demos 1528-1539 are the main set.
  ============================================================================ }
{$APPTYPE CONSOLE}

uses
  SysUtils,
  Colly.Types, Colly.Facade;

const
  BOOKS_URL = 'https://books.toscrape.com/';
  QUOTES_URL = 'https://quotes.toscrape.com/';
  PYTHON_URL = 'https://www.python.org/';
  BAD_URL = 'https://books.toscrape.com/this-page-does-not-exist-404';
  BOOKS_RULES = '{"row_selector":"article.product_pod","fields":[{"name":"title","selector":"h3 a","attr":"title"},{"name":"price","selector":"p.price_color"},{"name":"availability","selector":"p.instock.availability"},{"name":"link","selector":"h3 a","attr":"href"}]}';
  QUOTE_RULES = '{"row_selector":"div.quote","fields":[{"name":"text","selector":"span.text"},{"name":"author","selector":"small.author"},{"name":"tags","selector":"a.tag","all":true}]}';

var
  F: TCollyFacade;
  Info: TCollyServiceInfo;
  H: TCollyHealth;
  R: TCollyResult;
  Base: string;
  Pass, Total: Integer;

procedure Check(const Name: string; Cond: Boolean; const Detail: string);
begin
  Inc(Total);
  if Cond then Inc(Pass);
  if Cond then WriteLn(Format('[PASS] %s | %s', [Name, Detail]))
  else WriteLn(Format('[FAIL] %s | %s', [Name, Detail]));
end;

begin
  ExitCode := 1;
  Pass := 0; Total := 0;
  Base := '';
  if ParamCount >= 1 then Base := ParamStr(1);
  F := TCollyFacade.Create(Base, COLLY_DEFAULT_ENDPOINT, True);
  try
    if not F.EnsureService then
      begin
        WriteLn('SERVICE_NOT_READY: ', F.LastMessage.Text);
        Exit;
      end;

    Info := F.Info;
    Check('info', Info.Ok and (Pos('gocolly/colly', Info.Backend.Text) > 0), Info.Summary.Text);

    H := F.Health;
    Check('health', H.Ok and H.BackendReady, H.Summary.Text);

    R := F.FetchUrl(BOOKS_URL);
    Check('fetch_books', R.Ok and (R.Status = 200) and (R.LinksCount > 0), R.Summary.Text);

    R := F.ExtractUrl(BOOKS_URL, BOOKS_RULES);
    Check('extract_books', R.Ok and (R.RowCount = 20), R.Summary.Text);

    R := F.ExtractUrl(QUOTES_URL, QUOTE_RULES);
    Check('extract_quotes', R.Ok and (R.RowCount = 10), R.Summary.Text);

    R := F.AuditUrls([BOOKS_URL, QUOTES_URL, BAD_URL]);
    Check('audit_urls', R.Ok and (R.Count = 3) and (R.OKCount = 2) and (R.ErrorCount = 1), R.Summary.Text);

    R := F.RobotsUrl(PYTHON_URL);
    Check('robots_python', R.Ok and R.Found, R.Summary.Text);

    R := F.SitemapUrl(QUOTES_URL, 1, 3);
    Check('sitemap_quotes', R.Ok and (R.UrlCount > 0), R.Summary.Text);

    R := F.ContactsUrl(PYTHON_URL, 1, 4);
    Check('contacts_python', R.Ok and (R.PagesScanned > 0), R.Summary.Text);

    R := F.FetchUrl('not-a-valid-url');
    Check('error_invalid_url', (not R.Ok) and (R.ErrorCode = 'INVALID_URL'), 'code=' + R.ErrorCode.Text);

    WriteLn(Format('DELPHI_COMPAT %d/%d', [Pass, Total]));
    if (Total > 0) and (Pass = Total) then
      begin
        WriteLn('DELPHI_COMPAT_OK');
        ExitCode := 0;
      end
    else
      WriteLn('DELPHI_COMPAT_FAILED');
  finally
    F.Free;
  end;
end.