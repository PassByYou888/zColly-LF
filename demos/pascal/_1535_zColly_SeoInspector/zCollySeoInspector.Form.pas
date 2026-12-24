unit zCollySeoInspector.Form;
{ SEO 体检器 - SEO 体检器：检查 title、meta、canonical、OG、H1、图片 alt 与字数并导出报告。 }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

interface

uses
  SysUtils, Classes, Controls, Forms, StdCtrls, ExtCtrls, Graphics, Dialogs,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib,
  Colly.Types, Colly.Json, Colly.Protocol, Colly.Facade, CollyDemo.Kit;

type
  TfrmCollySeoInspector = class(TForm)
    pnlHeader: TPanel;
    lblTitle: TLabel;
    lblSub: TLabel;
    pnlBody: TPanel;
    lblInput1: TLabel;
    edtInput1: TEdit;
    lblInput2: TLabel;
    edtInput2: TEdit;
    btnRun: TButton;
    lblHint: TLabel;
    lblStatus: TLabel;
    memLog: TMemo;
    tmrAuto: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure btnRunClick(Sender: TObject);
    procedure tmrAutoTimer(Sender: TObject);
  private
    FFacade: TCollyFacade;
    FAuto, FRunning, FLastOk: Boolean;
    FBase, FJsonPath, FLogPath, FShotPath: string;
    FLog: TStringList;
    FLastSummary: string;
    procedure AppendLog(const S: string);
    procedure SetStatus(const S: string);
    function RunWork: Boolean;
    procedure SaveEvidence;
  end;

var
  frmCollySeoInspector: TfrmCollySeoInspector;

implementation

const
  C_PRODUCT_RULES = '{"row_selector":"article.product_pod","fields":[{"name":"title","selector":"h3 a","attr":"title"},{"name":"price","selector":"p.price_color"},{"name":"availability","selector":"p.instock.availability"},{"name":"link","selector":"h3 a","attr":"href"}]}';
  C_QUOTE_RULES = '{"row_selector":"div.quote","fields":[{"name":"text","selector":"span.text"},{"name":"author","selector":"small.author"},{"name":"tags","selector":"a.tag","all":true}]}';

{$R *.lfm}

procedure TfrmCollySeoInspector.AppendLog(const S: string);
begin
  if memLog <> nil then memLog.Lines.Add(S);
  if FLog <> nil then begin
    FLog.Add(FormatDateTime('yyyy-mm-dd hh:nn:ss', Now) + ' ' + S);
    if FLogPath <> '' then try FLog.SaveToFile(FLogPath); except end;
  end;
end;

procedure TfrmCollySeoInspector.SetStatus(const S: string);
begin
  if lblStatus <> nil then lblStatus.Caption := S;
  Application.ProcessMessages;
end;

procedure TfrmCollySeoInspector.FormCreate(Sender: TObject);
begin
  FAuto := HasCmd('auto'); FRunning := False; FLastOk := False; FLastSummary := '';
  FBase := CmdValue('base', '');
  FJsonPath := CmdValue('json', CapSideFile('result.json'));
  FLogPath := CmdValue('log', CapSideFile('run.log'));
  FShotPath := CmdValue('shot', CapSideFile('screen.png'));
  FLog := TStringList.Create;
  edtInput1.Text := CmdValue('url', 'https://books.toscrape.com/');
  edtInput2.Text := CmdValue('extra', 'seo_audit.txt');
  if FBase = '' then FBase := ExtractFileDir(ExtractFileDir(ParamStr(0)));
  FFacade := TCollyFacade.Create(FBase, COLLY_DEFAULT_ENDPOINT, True);
  AppendLog('SEO 体检器 已启动；端点 ipc:colly；基目录 ' + FBase);
  if FAuto then begin tmrAuto.Enabled := True; SetStatus('自动模式：准备执行…'); end
  else SetStatus('就绪：输入页面地址后开始体检');
end;

procedure TfrmCollySeoInspector.FormDestroy(Sender: TObject);
begin
  if FFacade <> nil then FFacade.Free;
  if FLog <> nil then FLog.Free;
end;

procedure TfrmCollySeoInspector.tmrAutoTimer(Sender: TObject);
begin
  tmrAuto.Enabled := False;
  RunWork;
  Application.ProcessMessages; Sleep(500); Application.ProcessMessages;
  SaveEvidence;
  Close;
end;

procedure TfrmCollySeoInspector.btnRunClick(Sender: TObject);
begin
  if not FRunning then RunWork;
end;

procedure TfrmCollySeoInspector.SaveEvidence;
var detail, json: string;
begin
  try
    if CapCaptureForm(Self, FShotPath, detail) then AppendLog('截图：' + FShotPath + ' [' + detail + ']')
    else AppendLog('截图失败：' + detail);
  except on e: Exception do AppendLog('截图异常：' + e.Message); end;
  json := '{"ok":' + BoolWord(FLastOk) + ',"url":' + JsonQuote(edtInput1.Text) +
    ',"extra":' + JsonQuote(edtInput2.Text) + ',"summary":' + JsonQuote(FLastSummary) +
    ',"screenshot":' + JsonQuote(FShotPath) +
    ',"ts":' + JsonQuote(FormatDateTime('yyyy-mm-dd hh:nn:ss', Now)) + '}';
  CapWriteText(FJsonPath, json);
  try FLog.SaveToFile(FLogPath); except end;
end;

function TfrmCollySeoInspector.RunWork: Boolean;
var
  url, extra: string;
  r: TCollyResult;
  ok: Boolean;
  it: TZ_JsonObject; rep, outName: string;
  i: Integer; h1s: TZ_JsonArray;
begin
  Result := False;
  if FRunning then Exit;
  FRunning := True; btnRun.Enabled := False;
  try
    try
      url := Trim(edtInput1.Text);
      extra := Trim(edtInput2.Text);
      FLastOk := False; FLastSummary := '';
      AppendLog('--- SEO 体检器：' + url);
      SetStatus('连接 zColly-LF 服务…');
      if not FFacade.EnsureService then
      begin
        AppendLog('服务不可用：' + FFacade.LastMessage.Text);
        FLastSummary := '服务不可用'; SetStatus('失败：服务不可用'); Exit;
      end;

      outName := extra; if outName = '' then outName := 'seo_audit.txt';
      AppendLog('SEO 体检：' + url);
      SetStatus('抓取页面并分析 SEO 项…');
      r := FFacade.AuditUrls([url]);
      AppendLog('audit：' + r.Summary);
      ok := r.Ok and (r.Count > 0) and (r.OKCount > 0);
      if ok then
      begin
        it := CollyParseText(r.DataJson).A['items'].O[0];
        rep := 'URL: ' + it.S['final_url'] + #13#10;
        rep := rep + 'HTTP 状态: ' + IntToStr(it.I['status']) + #13#10;
        rep := rep + 'Title: ' + it.S['title'] + #13#10;
        rep := rep + 'Meta Description: ' + it.S['meta_description'] + #13#10;
        rep := rep + 'Canonical: ' + it.S['canonical'] + #13#10;
        rep := rep + 'OG Title: ' + it.S['og_title'] + #13#10;
        rep := rep + 'OG Image: ' + it.S['og_image'] + #13#10;
        rep := rep + 'Language: ' + it.S['lang'] + #13#10;
        rep := rep + 'H1 count: ' + IntToStr(it.I['h1_count']) + #13#10;
        h1s := it.A['h1s'];
        if h1s <> nil then
          for i := 0 to h1s.Count - 1 do rep := rep + '  H1: ' + h1s.S[i] + #13#10;
        rep := rep + 'Images: ' + IntToStr(it.I['img_count']) + ' (missing alt: ' + IntToStr(it.I['img_missing_alt']) + ')' + #13#10;
        rep := rep + 'Links: ' + IntToStr(it.I['link_count']) + ' (internal ' + IntToStr(it.I['internal_links']) + ' / external ' + IntToStr(it.I['external_links']) + ')' + #13#10;
        rep := rep + 'Word count: ' + IntToStr(it.I['word_count']) + #13#10;
        rep := rep + 'Bytes: ' + IntToStr(it.I['bytes']) + #13#10;
        AppendLog(Copy(rep, 1, 4000));
        CapWriteText(ExtractFilePath(ParamStr(0)) + outName, rep);
        FLastSummary := Format('SEO 体检完成：HTTP %d，%d 词，%d 张图，缺 alt %d',
          [it.I['status'], it.I['word_count'], it.I['img_count'], it.I['img_missing_alt']]);
        AppendLog('报告已写入：' + outName);
      end else FLastSummary := r.Summary.Text;
      FLastOk := ok;
      if ok then begin SetStatus('完成：' + FLastSummary); AppendLog('DEMO_OK'); end
      else begin SetStatus('失败：' + FLastSummary); AppendLog('DEMO_FAILED'); end;
      Result := ok;
    except
      on e: Exception do
        begin
          AppendLog('异常：' + e.Message);
          FLastSummary := '异常：' + e.Message;
          SetStatus('异常：' + e.Message);
        end;
    end;
  finally
    btnRun.Enabled := True; FRunning := False;
  end;
end;

end.
