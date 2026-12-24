unit zCollyPaginationHarvester.Form;
{ 分页收割机 - 分页收割机：连续采集多页名言并去重作者，导出跨页 CSV。 }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

interface

uses
  SysUtils, Classes, Controls, Forms, StdCtrls, ExtCtrls, Graphics, Dialogs,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib,
  Colly.Types, Colly.Json, Colly.Protocol, Colly.Facade, CollyDemo.Kit;

type
  TfrmCollyPaginationHarvester = class(TForm)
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
  frmCollyPaginationHarvester: TfrmCollyPaginationHarvester;

implementation

const
  C_PRODUCT_RULES = '{"row_selector":"article.product_pod","fields":[{"name":"title","selector":"h3 a","attr":"title"},{"name":"price","selector":"p.price_color"},{"name":"availability","selector":"p.instock.availability"},{"name":"link","selector":"h3 a","attr":"href"}]}';
  C_QUOTE_RULES = '{"row_selector":"div.quote","fields":[{"name":"text","selector":"span.text"},{"name":"author","selector":"small.author"},{"name":"tags","selector":"a.tag","all":true}]}';

{$R *.lfm}

procedure TfrmCollyPaginationHarvester.AppendLog(const S: string);
begin
  if memLog <> nil then memLog.Lines.Add(S);
  if FLog <> nil then begin
    FLog.Add(FormatDateTime('yyyy-mm-dd hh:nn:ss', Now) + ' ' + S);
    if FLogPath <> '' then try FLog.SaveToFile(FLogPath); except end;
  end;
end;

procedure TfrmCollyPaginationHarvester.SetStatus(const S: string);
begin
  if lblStatus <> nil then lblStatus.Caption := S;
  Application.ProcessMessages;
end;

procedure TfrmCollyPaginationHarvester.FormCreate(Sender: TObject);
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
  AppendLog('分页收割机 已启动；端点 ipc:colly；基目录 ' + FBase);
  if FAuto then begin tmrAuto.Enabled := True; SetStatus('自动模式：准备执行…'); end
  else SetStatus('就绪：输入列表入口与页数后开始采集');
end;

procedure TfrmCollyPaginationHarvester.FormDestroy(Sender: TObject);
begin
  if FFacade <> nil then FFacade.Free;
  if FLog <> nil then FLog.Free;
end;

procedure TfrmCollyPaginationHarvester.tmrAutoTimer(Sender: TObject);
begin
  tmrAuto.Enabled := False;
  RunWork;
  Application.ProcessMessages; Sleep(500); Application.ProcessMessages;
  SaveEvidence;
  Close;
end;

procedure TfrmCollyPaginationHarvester.btnRunClick(Sender: TObject);
begin
  if not FRunning then RunWork;
end;

procedure TfrmCollyPaginationHarvester.SaveEvidence;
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

function TfrmCollyPaginationHarvester.RunWork: Boolean;
var
  url, extra: string;
  r: TCollyResult;
  ok: Boolean;
  root: TZ_JsonObject; rows: TZ_JsonArray; mp: TZ_JsonObject;
  i, p, maxp, scanned, total, totalTags: Integer; base, pageUrl, csv: string;
  authors: TStringList;
begin
  Result := False;
  if FRunning then Exit;
  FRunning := True; btnRun.Enabled := False;
  try
    try
      url := Trim(edtInput1.Text);
      extra := Trim(edtInput2.Text);
      FLastOk := False; FLastSummary := '';
      AppendLog('--- 分页收割机：' + url);
      SetStatus('连接 zColly-LF 服务…');
      if not FFacade.EnsureService then
      begin
        AppendLog('服务不可用：' + FFacade.LastMessage.Text);
        FLastSummary := '服务不可用'; SetStatus('失败：服务不可用'); Exit;
      end;

      maxp := StrToIntDef(extra, 3);
      if maxp < 1 then maxp := 1; if maxp > 6 then maxp := 6;
      base := url;
      if base[Length(base)] <> '/' then base := base + '/';
      AppendLog(Format('分页收割：%s；最多 %d 页', [base, maxp]));
      authors := TStringList.Create;
      try
        authors.Sorted := True; authors.Duplicates := dupIgnore;
        csv := 'page,author,quote,tags'#13#10;
        scanned := 0; total := 0; totalTags := 0;
        ok := False;
        for p := 1 to maxp do
        begin
          if p = 1 then pageUrl := base else pageUrl := base + 'page/' + IntToStr(p) + '/';
          SetStatus(Format('采集第 %d 页…', [p]));
          r := FFacade.ExtractUrl(pageUrl, C_QUOTE_RULES);
          if (not r.Ok) or (r.RowCount = 0) then
          begin
            AppendLog(Format('第 %d 页停止：%s', [p, r.Summary.Text]));
            Break;
          end;
          Inc(scanned);
          AppendLog(Format('第 %d 页：%d 条 | %s', [p, r.RowCount, pageUrl]));
          root := CollyParseText(r.DataJson);
          rows := root.A['rows'];
          if rows <> nil then
            for i := 0 to rows.Count - 1 do
            begin
              mp := rows.O[i].O['map'];
              Inc(total);
              authors.Add(mp.S['author']);
              if Pos(',', mp.S['tags']) > 0 then Inc(totalTags, 2) else if mp.S['tags'] <> '' then Inc(totalTags);
              csv := csv + IntToStr(p) + ',' + CsvQuote(mp.S['author']) + ',' + CsvQuote(mp.S['text']) + ',' + CsvQuote(mp.S['tags']) + #13#10;
              if i < 2 then AppendLog('  ' + mp.S['author'] + ' — ' + Copy(mp.S['text'], 1, 60));
            end;
        end;
        CapWriteText(ExtractFilePath(ParamStr(0)) + 'pagination_quotes.csv', csv);
        ok := (scanned > 0) and (total > 0);
        FLastSummary := Format('采集 %d 页 / %d 条 / %d 位作者', [scanned, total, authors.Count]);
        AppendLog('已导出 pagination_quotes.csv');
      finally
        authors.Free;
      end;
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
