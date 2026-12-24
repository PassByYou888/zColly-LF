unit zCollyContactExtractor.Form;
{ 联系人与资源抽取器 - 联系人与资源抽取器：扫描站点邮箱、社交链接、外链域名与文档资源。 }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

interface

uses
  SysUtils, Classes, Controls, Forms, StdCtrls, ExtCtrls, Graphics, Dialogs,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib,
  Colly.Types, Colly.Json, Colly.Protocol, Colly.Facade, CollyDemo.Kit;

type
  TfrmCollyContactExtractor = class(TForm)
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
  frmCollyContactExtractor: TfrmCollyContactExtractor;

implementation

const
  C_PRODUCT_RULES = '{"row_selector":"article.product_pod","fields":[{"name":"title","selector":"h3 a","attr":"title"},{"name":"price","selector":"p.price_color"},{"name":"availability","selector":"p.instock.availability"},{"name":"link","selector":"h3 a","attr":"href"}]}';
  C_QUOTE_RULES = '{"row_selector":"div.quote","fields":[{"name":"text","selector":"span.text"},{"name":"author","selector":"small.author"},{"name":"tags","selector":"a.tag","all":true}]}';

{$R *.lfm}

procedure TfrmCollyContactExtractor.AppendLog(const S: string);
begin
  if memLog <> nil then memLog.Lines.Add(S);
  if FLog <> nil then begin
    FLog.Add(FormatDateTime('yyyy-mm-dd hh:nn:ss', Now) + ' ' + S);
    if FLogPath <> '' then try FLog.SaveToFile(FLogPath); except end;
  end;
end;

procedure TfrmCollyContactExtractor.SetStatus(const S: string);
begin
  if lblStatus <> nil then lblStatus.Caption := S;
  Application.ProcessMessages;
end;

procedure TfrmCollyContactExtractor.FormCreate(Sender: TObject);
begin
  FAuto := HasCmd('auto'); FRunning := False; FLastOk := False; FLastSummary := '';
  FBase := CmdValue('base', '');
  FJsonPath := CmdValue('json', CapSideFile('result.json'));
  FLogPath := CmdValue('log', CapSideFile('run.log'));
  FShotPath := CmdValue('shot', CapSideFile('screen.png'));
  FLog := TStringList.Create;
  edtInput1.Text := CmdValue('url', 'https://www.python.org/');
  edtInput2.Text := CmdValue('extra', '4');
  if FBase = '' then FBase := ExtractFileDir(ExtractFileDir(ParamStr(0)));
  FFacade := TCollyFacade.Create(FBase, COLLY_DEFAULT_ENDPOINT, True);
  AppendLog('联系人与资源抽取器 已启动；端点 ipc:colly；基目录 ' + FBase);
  if FAuto then begin tmrAuto.Enabled := True; SetStatus('自动模式：准备执行…'); end
  else SetStatus('就绪：输入站点地址后开始扫描');
end;

procedure TfrmCollyContactExtractor.FormDestroy(Sender: TObject);
begin
  if FFacade <> nil then FFacade.Free;
  if FLog <> nil then FLog.Free;
end;

procedure TfrmCollyContactExtractor.tmrAutoTimer(Sender: TObject);
begin
  tmrAuto.Enabled := False;
  RunWork;
  Application.ProcessMessages; Sleep(500); Application.ProcessMessages;
  SaveEvidence;
  Close;
end;

procedure TfrmCollyContactExtractor.btnRunClick(Sender: TObject);
begin
  if not FRunning then RunWork;
end;

procedure TfrmCollyContactExtractor.SaveEvidence;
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

function TfrmCollyContactExtractor.RunWork: Boolean;
var
  url, extra: string;
  r: TCollyResult;
  ok: Boolean;
  root: TZ_JsonObject; arr: TZ_JsonArray; obj: TZ_JsonObject;
  i, maxp, nMail, nSocial, nAsset, nDom: Integer; csv: string;
begin
  Result := False;
  if FRunning then Exit;
  FRunning := True; btnRun.Enabled := False;
  try
    try
      url := Trim(edtInput1.Text);
      extra := Trim(edtInput2.Text);
      FLastOk := False; FLastSummary := '';
      AppendLog('--- 联系人与资源抽取器：' + url);
      SetStatus('连接 zColly-LF 服务…');
      if not FFacade.EnsureService then
      begin
        AppendLog('服务不可用：' + FFacade.LastMessage.Text);
        FLastSummary := '服务不可用'; SetStatus('失败：服务不可用'); Exit;
      end;

      maxp := StrToIntDef(extra, 4);
      if maxp < 1 then maxp := 1; if maxp > 8 then maxp := 8;
      AppendLog(Format('扫描联系人与资源：%s（最多 %d 页）', [url, maxp]));
      SetStatus('扫描页面中的邮箱/社交/资源…');
      r := FFacade.ContactsUrl(url, 1, maxp);
      AppendLog('contacts：' + r.Summary);
      ok := r.Ok and (r.PagesScanned > 0);
      nMail := 0; nSocial := 0; nAsset := 0; nDom := 0;
      if ok then
      begin
        root := CollyParseText(r.DataJson);
        csv := 'type,value,source,text'#13#10;
        arr := root.A['emails'];
        if arr <> nil then
          for i := 0 to arr.Count - 1 do
          begin
            Inc(nMail);
            AppendLog('[EMAIL] ' + arr.S[i]);
            csv := csv + 'email,' + CsvQuote(arr.S[i]) + ',, ' + #13#10;
          end;
        arr := root.A['social_links'];
        if arr <> nil then
          for i := 0 to arr.Count - 1 do
          begin
            Inc(nSocial);
            obj := arr.O[i];
            if i < 12 then AppendLog('[SOCIAL] ' + obj.S['url'] + ' | ' + obj.S['text']);
            csv := csv + 'social,' + CsvQuote(obj.S['url']) + ',' + CsvQuote(obj.S['source']) + ',' + CsvQuote(obj.S['text']) + #13#10;
          end;
        arr := root.A['assets'];
        if arr <> nil then
          for i := 0 to arr.Count - 1 do
          begin
            Inc(nAsset);
            obj := arr.O[i];
            AppendLog('[ASSET] ' + obj.S['url']);
            csv := csv + 'asset,' + CsvQuote(obj.S['url']) + ',' + CsvQuote(obj.S['source']) + ',' + CsvQuote(obj.S['text']) + #13#10;
          end;
        arr := root.A['external_domains'];
        if arr <> nil then
          for i := 0 to arr.Count - 1 do
          begin
            Inc(nDom);
            if i < 15 then AppendLog('[DOMAIN] ' + arr.S[i]);
            csv := csv + 'domain,' + CsvQuote(arr.S[i]) + ',, ' + #13#10;
          end;
        CapWriteText(ExtractFilePath(ParamStr(0)) + 'contacts_report.csv', csv);
        FLastSummary := Format('扫描 %d 页：邮箱 %d，社交 %d，资源 %d，外域 %d', [r.PagesScanned, nMail, nSocial, nAsset, nDom]);
        AppendLog('已导出 contacts_report.csv');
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
