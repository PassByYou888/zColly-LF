unit zCollyPageReader.Form;
{ 清爽阅读器 - 单页阅读稿抽取 }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

interface

uses
  SysUtils, Classes, Controls, Forms, StdCtrls, ExtCtrls, Graphics, Dialogs, Math,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib,
  Colly.Types, Colly.Json, Colly.Protocol, Colly.Facade, CollyDemo.Kit;

type
  TfrmCollyPageReader = class(TForm)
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
  frmCollyPageReader: TfrmCollyPageReader;

implementation

{$R *.lfm}

procedure TfrmCollyPageReader.AppendLog(const S: string);
begin
  if memLog <> nil then memLog.Lines.Add(S);
  if FLog <> nil then begin
    FLog.Add(FormatDateTime('yyyy-mm-dd hh:nn:ss', Now) + ' ' + S);
    if FLogPath <> '' then try FLog.SaveToFile(FLogPath); except end;
  end;
end;

procedure TfrmCollyPageReader.SetStatus(const S: string);
begin
  if lblStatus <> nil then lblStatus.Caption := S;
  Application.ProcessMessages;
end;

procedure TfrmCollyPageReader.FormCreate(Sender: TObject);
begin
  FAuto := HasCmd('auto'); FRunning := False; FLastOk := False; FLastSummary := '';
  FBase := CmdValue('base', '');
  FJsonPath := CmdValue('json', CapSideFile('result.json'));
  FLogPath := CmdValue('log', CapSideFile('run.log'));
  FShotPath := CmdValue('shot', CapSideFile('screen.png'));
  FLog := TStringList.Create;
  edtInput1.Text := CmdValue('input1', 'https://www.gutenberg.org/about/');
  edtInput2.Text := CmdValue('input2', 'page_reader.txt');
  if FBase = '' then FBase := ExtractFileDir(ExtractFileDir(ParamStr(0)));
  FFacade := TCollyFacade.Create(FBase, COLLY_DEFAULT_ENDPOINT, True);
  AppendLog('清爽阅读器 已启动；端点 ipc:colly；基目录 ' + FBase);
  if FAuto then begin tmrAuto.Enabled := True; SetStatus('自动模式：准备执行…'); end
  else SetStatus('就绪：输入页面地址开始正文抽取');
end;

procedure TfrmCollyPageReader.FormDestroy(Sender: TObject);
begin
  if FFacade <> nil then FFacade.Free;
  if FLog <> nil then FLog.Free;
end;

procedure TfrmCollyPageReader.tmrAutoTimer(Sender: TObject);
begin
  tmrAuto.Enabled := False;
  RunWork;
  Application.ProcessMessages; Sleep(500); Application.ProcessMessages;
  SaveEvidence;
  Close;
end;

procedure TfrmCollyPageReader.btnRunClick(Sender: TObject);
begin
  if not FRunning then RunWork;
end;

procedure TfrmCollyPageReader.SaveEvidence;
var detail, json: string;
begin
  try
    if CapCaptureForm(Self, FShotPath, detail) then AppendLog('截图：' + FShotPath + ' [' + detail + ']')
    else AppendLog('截图失败：' + detail);
  except on e: Exception do AppendLog('截图异常：' + e.Message); end;
  json := '{"ok":' + BoolWord(FLastOk) + ',"input1":' + JsonQuote(edtInput1.Text) +
    ',"input2":' + JsonQuote(edtInput2.Text) + ',"summary":' + JsonQuote(FLastSummary) +
    ',"screenshot":' + JsonQuote(FShotPath) +
    ',"ts":' + JsonQuote(FormatDateTime('yyyy-mm-dd hh:nn:ss', Now)) + '}';
  CapWriteText(FJsonPath, json);
  try FLog.SaveToFile(FLogPath); except end;
end;

function TfrmCollyPageReader.RunWork: Boolean;
var
  url, outName, body, outText: string;
  r: TCollyResult;
  ok: Boolean;
begin
  Result := False;
  if FRunning then Exit;
  FRunning := True; btnRun.Enabled := False;
  try
    try
      url := Trim(edtInput1.Text);
      outName := Trim(edtInput2.Text);
      if outName = '' then outName := 'page_reader.txt';
      FLastOk := False; FLastSummary := '';
      AppendLog('--- 清爽阅读器：抽取单页标题与正文');
      SetStatus('连接 zColly-LF 服务…');
      if not FFacade.EnsureService then
      begin
        AppendLog('服务不可用：' + FFacade.LastMessage.Text);
        FLastSummary := '服务不可用'; SetStatus('失败：服务不可用'); Exit;
      end;
      AppendLog('目标页面：' + url);
      SetStatus('抓取页面并抽取正文…');
      r := FFacade.FetchUrl(url);
      AppendLog('fetch：' + r.Summary.Text);
      body := r.Text.Text;
      ok := r.Ok and (Length(Trim(body)) > 0);
      if ok then
      begin
        outText := 'URL: ' + r.FinalUrl.Text + #13#10 +
          'HTTP: ' + IntToStr(r.Status) + #13#10 +
          'Title: ' + r.Title.Text + #13#10 +
          'Links: ' + IntToStr(r.LinksCount) + #13#10 +
          'Text chars: ' + IntToStr(Length(body)) + #13#10 +
          '----------------------------------------'#13#10 + body + #13#10;
        CapWriteText(ExtractFilePath(ParamStr(0)) + outName, outText);
        AppendLog('标题：' + r.Title.Text);
        AppendLog('正文预览：' + Copy(StringReplace(body, #13#10, ' ', [rfReplaceAll]), 1, 260));
        AppendLog('阅读稿已写入：' + outName);
        FLastSummary := Format('阅读稿 %s：HTTP %d，正文 %d 字符，%d 条链接',
          [outName, r.Status, Length(body), r.LinksCount]);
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
