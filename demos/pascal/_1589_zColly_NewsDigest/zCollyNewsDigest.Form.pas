unit zCollyNewsDigest.Form;
{ 技术新闻摘要器 - 技术新闻摘要提取 }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

interface

uses
  SysUtils, Classes, Controls, Forms, StdCtrls, ExtCtrls, Graphics, Dialogs, Math,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib,
  Colly.Types, Colly.Json, Colly.Protocol, Colly.Facade, CollyDemo.Kit;

type
  TfrmCollyNewsDigest = class(TForm)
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
  frmCollyNewsDigest: TfrmCollyNewsDigest;

implementation

const
  C_NEWS_RULES = '{"row_selector":".most-recent-posts ul.menu li","fields":[{"name":"date","selector":"time"},{"name":"title","selector":"h3 a"},{"name":"link","selector":"h3 a","attr":"href"}]}';

{$R *.lfm}

procedure TfrmCollyNewsDigest.AppendLog(const S: string);
begin
  if memLog <> nil then memLog.Lines.Add(S);
  if FLog <> nil then begin
    FLog.Add(FormatDateTime('yyyy-mm-dd hh:nn:ss', Now) + ' ' + S);
    if FLogPath <> '' then try FLog.SaveToFile(FLogPath); except end;
  end;
end;

procedure TfrmCollyNewsDigest.SetStatus(const S: string);
begin
  if lblStatus <> nil then lblStatus.Caption := S;
  Application.ProcessMessages;
end;

procedure TfrmCollyNewsDigest.FormCreate(Sender: TObject);
begin
  FAuto := HasCmd('auto'); FRunning := False; FLastOk := False; FLastSummary := '';
  FBase := CmdValue('base', '');
  FJsonPath := CmdValue('json', CapSideFile('result.json'));
  FLogPath := CmdValue('log', CapSideFile('run.log'));
  FShotPath := CmdValue('shot', CapSideFile('screen.png'));
  FLog := TStringList.Create;
  edtInput1.Text := CmdValue('input1', 'https://www.python.org/blogs/');
  edtInput2.Text := CmdValue('input2', 'news_digest.csv');
  if FBase = '' then FBase := ExtractFileDir(ExtractFileDir(ParamStr(0)));
  FFacade := TCollyFacade.Create(FBase, COLLY_DEFAULT_ENDPOINT, True);
  AppendLog('技术新闻摘要器 已启动；端点 ipc:colly；基目录 ' + FBase);
  if FAuto then begin tmrAuto.Enabled := True; SetStatus('自动模式：准备执行…'); end
  else SetStatus('就绪：输入新闻列表页开始摘要提取');
end;

procedure TfrmCollyNewsDigest.FormDestroy(Sender: TObject);
begin
  if FFacade <> nil then FFacade.Free;
  if FLog <> nil then FLog.Free;
end;

procedure TfrmCollyNewsDigest.tmrAutoTimer(Sender: TObject);
begin
  tmrAuto.Enabled := False;
  RunWork;
  Application.ProcessMessages; Sleep(500); Application.ProcessMessages;
  SaveEvidence;
  Close;
end;

procedure TfrmCollyNewsDigest.btnRunClick(Sender: TObject);
begin
  if not FRunning then RunWork;
end;

procedure TfrmCollyNewsDigest.SaveEvidence;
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

function TfrmCollyNewsDigest.RunWork: Boolean;
var
  url, outName: string;
  r: TCollyResult;
  ok: Boolean;
  root: TZ_JsonObject; rows: TZ_JsonArray; mp: TZ_JsonObject;
  i, shown: Integer; csv, title, dateS, link: string;
begin
  Result := False;
  if FRunning then Exit;
  FRunning := True; btnRun.Enabled := False;
  try
    try
      url := Trim(edtInput1.Text);
      outName := Trim(edtInput2.Text);
      if outName = '' then outName := 'news_digest.csv';
      FLastOk := False; FLastSummary := '';
      AppendLog('--- 技术新闻摘要器：' + url);
      SetStatus('连接 zColly-LF 服务…');
      if not FFacade.EnsureService then
      begin
        AppendLog('服务不可用：' + FFacade.LastMessage.Text);
        FLastSummary := '服务不可用'; SetStatus('失败：服务不可用'); Exit;
      end;
      AppendLog('规则：抓取列表标题/日期/链接，生成新闻摘要 CSV');
      SetStatus('抓取并结构化新闻列表…');
      r := FFacade.ExtractUrl(url, C_NEWS_RULES);
      AppendLog('extract：' + r.Summary.Text);
      ok := False; shown := 0;
      csv := 'date,title,link'#13#10;
      if r.Ok then
      begin
        root := CollyParseText(r.DataJson);
        rows := root.A['rows'];
        if rows <> nil then
        begin
          for i := 0 to rows.Count - 1 do
          begin
            mp := rows.O[i].O['map'];
            dateS := mp.S['date'];
            title := mp.S['title'];
            link := mp.S['link'];
            if title = '' then Continue;
            csv := csv + CsvQuote(dateS) + ',' + CsvQuote(title) + ',' + CsvQuote(link) + #13#10;
            if shown < 20 then
            begin
              AppendLog(Format('%02d %s | %s | %s', [i + 1, dateS, title, link]));
              Inc(shown);
            end;
          end;
          ok := rows.Count > 0;
          FLastSummary := Format('采集 %d 条新闻，导出 %s', [rows.Count, outName]);
          CapWriteText(ExtractFilePath(ParamStr(0)) + outName, csv);
          AppendLog('摘要已写入：' + outName);
        end;
      end;
      if not ok then FLastSummary := r.Summary.Text;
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
