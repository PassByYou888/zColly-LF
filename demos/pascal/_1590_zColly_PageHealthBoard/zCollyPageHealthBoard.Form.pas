unit zCollyPageHealthBoard.Form;
{ 站点健康巡检板 - 多页面健康巡检 }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

interface

uses
  SysUtils, Classes, Controls, Forms, StdCtrls, ExtCtrls, Graphics, Dialogs, Math,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib,
  Colly.Types, Colly.Json, Colly.Protocol, Colly.Facade, CollyDemo.Kit;

type
  TfrmCollyPageHealthBoard = class(TForm)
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
  frmCollyPageHealthBoard: TfrmCollyPageHealthBoard;

implementation

{$R *.lfm}

procedure TfrmCollyPageHealthBoard.AppendLog(const S: string);
begin
  if memLog <> nil then memLog.Lines.Add(S);
  if FLog <> nil then begin
    FLog.Add(FormatDateTime('yyyy-mm-dd hh:nn:ss', Now) + ' ' + S);
    if FLogPath <> '' then try FLog.SaveToFile(FLogPath); except end;
  end;
end;

procedure TfrmCollyPageHealthBoard.SetStatus(const S: string);
begin
  if lblStatus <> nil then lblStatus.Caption := S;
  Application.ProcessMessages;
end;

procedure TfrmCollyPageHealthBoard.FormCreate(Sender: TObject);
begin
  FAuto := HasCmd('auto'); FRunning := False; FLastOk := False; FLastSummary := '';
  FBase := CmdValue('base', '');
  FJsonPath := CmdValue('json', CapSideFile('result.json'));
  FLogPath := CmdValue('log', CapSideFile('run.log'));
  FShotPath := CmdValue('shot', CapSideFile('screen.png'));
  FLog := TStringList.Create;
  edtInput1.Text := CmdValue('input1', 'https://www.python.org/,https://docs.python.org/3/tutorial/,https://quotes.toscrape.com/,https://www.gutenberg.org/about/,https://httpbin.org/status/404');
  edtInput2.Text := CmdValue('input2', 'page_health.csv');
  if FBase = '' then FBase := ExtractFileDir(ExtractFileDir(ParamStr(0)));
  FFacade := TCollyFacade.Create(FBase, COLLY_DEFAULT_ENDPOINT, True);
  AppendLog('站点健康巡检板 已启动；端点 ipc:colly；基目录 ' + FBase);
  if FAuto then begin tmrAuto.Enabled := True; SetStatus('自动模式：准备执行…'); end
  else SetStatus('就绪：输入 URL 列表开始健康巡检');
end;

procedure TfrmCollyPageHealthBoard.FormDestroy(Sender: TObject);
begin
  if FFacade <> nil then FFacade.Free;
  if FLog <> nil then FLog.Free;
end;

procedure TfrmCollyPageHealthBoard.tmrAutoTimer(Sender: TObject);
begin
  tmrAuto.Enabled := False;
  RunWork;
  Application.ProcessMessages; Sleep(500); Application.ProcessMessages;
  SaveEvidence;
  Close;
end;

procedure TfrmCollyPageHealthBoard.btnRunClick(Sender: TObject);
begin
  if not FRunning then RunWork;
end;

procedure TfrmCollyPageHealthBoard.SaveEvidence;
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

function TfrmCollyPageHealthBoard.RunWork: Boolean;
var
  raw, outName: string;
  r: TCollyResult;
  ok: Boolean;
  root: TZ_JsonObject; items: TZ_JsonArray; it: TZ_JsonObject;
  i, ok2xx, bad, code: Integer;
  csv, pageUrl, title, errS, line: string;
  targetList: array of string;
  sl: TStringList;
begin
  Result := False;
  if FRunning then Exit;
  FRunning := True; btnRun.Enabled := False;
  try
    try
      raw := Trim(edtInput1.Text);
      outName := Trim(edtInput2.Text);
      if outName = '' then outName := 'page_health.csv';
      FLastOk := False; FLastSummary := '';
      AppendLog('--- 站点健康巡检板：多 URL 批量体检');
      SetStatus('连接 zColly-LF 服务…');
      if not FFacade.EnsureService then
      begin
        AppendLog('服务不可用：' + FFacade.LastMessage.Text);
        FLastSummary := '服务不可用'; SetStatus('失败：服务不可用'); Exit;
      end;
      sl := TStringList.Create;
      try
        sl.Delimiter := ','; sl.StrictDelimiter := True;
        sl.DelimitedText := raw;
        for i := 0 to sl.Count - 1 do
          if Trim(sl[i]) <> '' then
          begin
            SetLength(targetList, Length(targetList) + 1);
            targetList[High(targetList)] := Trim(sl[i]);
          end;
      finally
        sl.Free;
      end;
      AppendLog(Format('巡检目标 %d 个 URL', [Length(targetList)]));
      SetStatus(Format('批量抓取并体检 %d 个页面…', [Length(targetList)]));
      r := FFacade.AuditUrls(targetList);
      AppendLog('audit：' + r.Summary.Text);
      ok := r.Ok and (r.Count > 0) and (r.OKCount > 0);
      ok2xx := 0; bad := 0;
      if ok then
      begin
        root := CollyParseText(r.DataJson);
        items := root.A['items'];
        csv := 'url,ok,status,title,word_count,h1_count,img_missing_alt,links,elapsed_ms,error'#13#10;
        if items <> nil then
          for i := 0 to items.Count - 1 do
          begin
            it := items.O[i];
            pageUrl := CollyGetS(it, 'final_url', '').Text;
            if pageUrl = '' then pageUrl := CollyGetS(it, 'url', '').Text;
            title := CollyGetS(it, 'title', '').Text;
            code := CollyGetI(it, 'status', 0);
            errS := CollyGetS(it, 'error', '').Text;
            if CollyGetB(it, 'ok', False) and (code >= 200) and (code < 300) then Inc(ok2xx)
            else Inc(bad);
            line := Format('%s | HTTP %d | %d 词 | H1 %d | 图缺alt %d | 链接 %d', [
              title, code, CollyGetI(it, 'word_count', 0), CollyGetI(it, 'h1_count', 0),
              CollyGetI(it, 'img_missing_alt', 0), CollyGetI(it, 'link_count', 0)]);
            if errS <> '' then line := line + ' | ' + errS;
            AppendLog(Format('%d. %s -> %s', [i + 1, pageUrl, line]));
            csv := csv + CsvQuote(pageUrl) + ',' + BoolWord(CollyGetB(it, 'ok', False)) + ',' +
              IntToStr(code) + ',' + CsvQuote(title) + ',' + IntToStr(CollyGetI(it, 'word_count', 0)) + ',' +
              IntToStr(CollyGetI(it, 'h1_count', 0)) + ',' + IntToStr(CollyGetI(it, 'img_missing_alt', 0)) + ',' +
              IntToStr(CollyGetI(it, 'link_count', 0)) + ',' + IntToStr(CollyGetI(it, 'elapsed_ms', 0)) + ',' + CsvQuote(errS) + #13#10;
          end;
        CapWriteText(ExtractFilePath(ParamStr(0)) + outName, csv);
        AppendLog('巡检明细已写入：' + outName);
        FLastSummary := Format('巡检 %d 页：HTTP 2xx %d 页，异常 %d 页', [r.Count, ok2xx, bad]);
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
