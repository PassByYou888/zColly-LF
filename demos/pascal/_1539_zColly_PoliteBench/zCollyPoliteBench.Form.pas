unit zCollyPoliteBench.Form;
{ 礼貌抓取基准测试 - 礼貌抓取基准：对比快速并发与礼貌限速两种抓取配置的耗时与页数。 }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

interface

uses
  SysUtils, Classes, Controls, Forms, StdCtrls, ExtCtrls, Graphics, Dialogs,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib,
  Colly.Types, Colly.Json, Colly.Protocol, Colly.Facade, CollyDemo.Kit;

type
  TfrmCollyPoliteBench = class(TForm)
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
  frmCollyPoliteBench: TfrmCollyPoliteBench;

implementation

const
  C_PRODUCT_RULES = '{"row_selector":"article.product_pod","fields":[{"name":"title","selector":"h3 a","attr":"title"},{"name":"price","selector":"p.price_color"},{"name":"availability","selector":"p.instock.availability"},{"name":"link","selector":"h3 a","attr":"href"}]}';
  C_QUOTE_RULES = '{"row_selector":"div.quote","fields":[{"name":"text","selector":"span.text"},{"name":"author","selector":"small.author"},{"name":"tags","selector":"a.tag","all":true}]}';

{$R *.lfm}

procedure TfrmCollyPoliteBench.AppendLog(const S: string);
begin
  if memLog <> nil then memLog.Lines.Add(S);
  if FLog <> nil then begin
    FLog.Add(FormatDateTime('yyyy-mm-dd hh:nn:ss', Now) + ' ' + S);
    if FLogPath <> '' then try FLog.SaveToFile(FLogPath); except end;
  end;
end;

procedure TfrmCollyPoliteBench.SetStatus(const S: string);
begin
  if lblStatus <> nil then lblStatus.Caption := S;
  Application.ProcessMessages;
end;

procedure TfrmCollyPoliteBench.FormCreate(Sender: TObject);
begin
  FAuto := HasCmd('auto'); FRunning := False; FLastOk := False; FLastSummary := '';
  FBase := CmdValue('base', '');
  FJsonPath := CmdValue('json', CapSideFile('result.json'));
  FLogPath := CmdValue('log', CapSideFile('run.log'));
  FShotPath := CmdValue('shot', CapSideFile('screen.png'));
  FLog := TStringList.Create;
  edtInput1.Text := CmdValue('url', 'https://quotes.toscrape.com/');
  edtInput2.Text := CmdValue('extra', '3');
  if FBase = '' then FBase := ExtractFileDir(ExtractFileDir(ParamStr(0)));
  FFacade := TCollyFacade.Create(FBase, COLLY_DEFAULT_ENDPOINT, True);
  AppendLog('礼貌抓取基准测试 已启动；端点 ipc:colly；基目录 ' + FBase);
  if FAuto then begin tmrAuto.Enabled := True; SetStatus('自动模式：准备执行…'); end
  else SetStatus('就绪：输入测试站点后开始基准测试');
end;

procedure TfrmCollyPoliteBench.FormDestroy(Sender: TObject);
begin
  if FFacade <> nil then FFacade.Free;
  if FLog <> nil then FLog.Free;
end;

procedure TfrmCollyPoliteBench.tmrAutoTimer(Sender: TObject);
begin
  tmrAuto.Enabled := False;
  RunWork;
  Application.ProcessMessages; Sleep(500); Application.ProcessMessages;
  SaveEvidence;
  Close;
end;

procedure TfrmCollyPoliteBench.btnRunClick(Sender: TObject);
begin
  if not FRunning then RunWork;
end;

procedure TfrmCollyPoliteBench.SaveEvidence;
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

function TfrmCollyPoliteBench.RunWork: Boolean;
var
  url, extra: string;
  r: TCollyResult;
  ok: Boolean;
  maxp: Integer; p1, p2, tpl, csv: string;
  r1, r2: TCollyResult; t0, t1: QWord; fastWall, politeWall: Integer;
begin
  Result := False;
  if FRunning then Exit;
  FRunning := True; btnRun.Enabled := False;
  try
    try
      url := Trim(edtInput1.Text);
      extra := Trim(edtInput2.Text);
      FLastOk := False; FLastSummary := '';
      AppendLog('--- 礼貌抓取基准测试：' + url);
      SetStatus('连接 zColly-LF 服务…');
      if not FFacade.EnsureService then
      begin
        AppendLog('服务不可用：' + FFacade.LastMessage.Text);
        FLastSummary := '服务不可用'; SetStatus('失败：服务不可用'); Exit;
      end;

      maxp := StrToIntDef(extra, 3);
      if maxp < 1 then maxp := 1; if maxp > 6 then maxp := 6;
      tpl := '{"url":"' + CollyJsonEscape(url) + '","max_depth":1,"max_pages":' + IntToStr(maxp) +
        ',"delay_ms":%d,"parallelism":%d}';
      p1 := Format(tpl, [0, 4]);
      p2 := Format(tpl, [400, 1]);
      AppendLog(Format('基准测试：%s；每轮最多 %d 页', [url, maxp]));
      SetStatus('第 1 轮：快速并发（delay=0ms, parallel=4）…');
      t0 := GetTickCount64; r1 := FFacade.Crawl(p1); t1 := GetTickCount64;
      fastWall := Integer(t1 - t0);
      AppendLog(Format('快速并发：pages=%d links=%d elapsed=%.0fms wall=%dms', [r1.TotalPages, r1.TotalLinks, r1.ElapsedMs, fastWall]));
      SetStatus('第 2 轮：礼貌限速（delay=400ms, parallel=1）…');
      t0 := GetTickCount64; r2 := FFacade.Crawl(p2); t1 := GetTickCount64;
      politeWall := Integer(t1 - t0);
      AppendLog(Format('礼貌限速：pages=%d links=%d elapsed=%.0fms wall=%dms', [r2.TotalPages, r2.TotalLinks, r2.ElapsedMs, politeWall]));
      ok := r1.Ok and r2.Ok and (r1.TotalPages > 0) and (r2.TotalPages > 0);
      if ok then
      begin
        csv := 'mode,delay_ms,parallelism,pages,links,elapsed_ms,wall_ms'#13#10;
        csv := csv + Format('fast,0,4,%d,%d,%.0f,%d', [r1.TotalPages, r1.TotalLinks, r1.ElapsedMs, fastWall]) + #13#10;
        csv := csv + Format('polite,400,1,%d,%d,%.0f,%d', [r2.TotalPages, r2.TotalLinks, r2.ElapsedMs, politeWall]) + #13#10;
        CapWriteText(ExtractFilePath(ParamStr(0)) + 'polite_bench.csv', csv);
        FLastSummary := Format('快速 %dms vs 礼貌 %dms；推荐礼貌配置用于生产抓取', [fastWall, politeWall]);
        AppendLog('已导出 polite_bench.csv');
      end else FLastSummary := r1.Summary.Text + ' / ' + r2.Summary.Text;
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
