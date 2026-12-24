unit zCollyPriceMonitor.Form;
{ 价格监控告警器 - 价格监控告警：采集商品价格并与阈值比较，导出价格告警 CSV。 }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

interface

uses
  SysUtils, Classes, Controls, Forms, StdCtrls, ExtCtrls, Graphics, Dialogs,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib,
  Colly.Types, Colly.Json, Colly.Protocol, Colly.Facade, CollyDemo.Kit;

type
  TfrmCollyPriceMonitor = class(TForm)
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
  frmCollyPriceMonitor: TfrmCollyPriceMonitor;

implementation

const
  C_PRODUCT_RULES = '{"row_selector":"article.product_pod","fields":[{"name":"title","selector":"h3 a","attr":"title"},{"name":"price","selector":"p.price_color"},{"name":"availability","selector":"p.instock.availability"},{"name":"link","selector":"h3 a","attr":"href"}]}';
  C_QUOTE_RULES = '{"row_selector":"div.quote","fields":[{"name":"text","selector":"span.text"},{"name":"author","selector":"small.author"},{"name":"tags","selector":"a.tag","all":true}]}';

{$R *.lfm}

procedure TfrmCollyPriceMonitor.AppendLog(const S: string);
begin
  if memLog <> nil then memLog.Lines.Add(S);
  if FLog <> nil then begin
    FLog.Add(FormatDateTime('yyyy-mm-dd hh:nn:ss', Now) + ' ' + S);
    if FLogPath <> '' then try FLog.SaveToFile(FLogPath); except end;
  end;
end;

procedure TfrmCollyPriceMonitor.SetStatus(const S: string);
begin
  if lblStatus <> nil then lblStatus.Caption := S;
  Application.ProcessMessages;
end;

procedure TfrmCollyPriceMonitor.FormCreate(Sender: TObject);
begin
  FAuto := HasCmd('auto'); FRunning := False; FLastOk := False; FLastSummary := '';
  FBase := CmdValue('base', '');
  FJsonPath := CmdValue('json', CapSideFile('result.json'));
  FLogPath := CmdValue('log', CapSideFile('run.log'));
  FShotPath := CmdValue('shot', CapSideFile('screen.png'));
  FLog := TStringList.Create;
  edtInput1.Text := CmdValue('url', 'https://books.toscrape.com/');
  edtInput2.Text := CmdValue('extra', '30');
  if FBase = '' then FBase := ExtractFileDir(ExtractFileDir(ParamStr(0)));
  FFacade := TCollyFacade.Create(FBase, COLLY_DEFAULT_ENDPOINT, True);
  AppendLog('价格监控告警器 已启动；端点 ipc:colly；基目录 ' + FBase);
  if FAuto then begin tmrAuto.Enabled := True; SetStatus('自动模式：准备执行…'); end
  else SetStatus('就绪：输入商品地址与价格阈值后开始监控');
end;

procedure TfrmCollyPriceMonitor.FormDestroy(Sender: TObject);
begin
  if FFacade <> nil then FFacade.Free;
  if FLog <> nil then FLog.Free;
end;

procedure TfrmCollyPriceMonitor.tmrAutoTimer(Sender: TObject);
begin
  tmrAuto.Enabled := False;
  RunWork;
  Application.ProcessMessages; Sleep(500); Application.ProcessMessages;
  SaveEvidence;
  Close;
end;

procedure TfrmCollyPriceMonitor.btnRunClick(Sender: TObject);
begin
  if not FRunning then RunWork;
end;

procedure TfrmCollyPriceMonitor.SaveEvidence;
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

function TfrmCollyPriceMonitor.RunWork: Boolean;
var
  url, extra: string;
  r: TCollyResult;
  ok: Boolean;
  root: TZ_JsonObject; rows: TZ_JsonArray; mp: TZ_JsonObject;
  i, k, cheap, above, thPence, pence, code, cheapPence: Integer; pstr, digits, line, csv: string;
  cheapTitle, cheapPrice: string; thFloat: Double;
begin
  Result := False;
  if FRunning then Exit;
  FRunning := True; btnRun.Enabled := False;
  try
    try
      url := Trim(edtInput1.Text);
      extra := Trim(edtInput2.Text);
      FLastOk := False; FLastSummary := '';
      AppendLog('--- 价格监控告警器：' + url);
      SetStatus('连接 zColly-LF 服务…');
      if not FFacade.EnsureService then
      begin
        AppendLog('服务不可用：' + FFacade.LastMessage.Text);
        FLastSummary := '服务不可用'; SetStatus('失败：服务不可用'); Exit;
      end;

      thFloat := StrToFloatDef(extra, 30);
      thPence := Round(thFloat * 100);
      AppendLog(Format('价格监控：%s；阈值 £%.2f', [url, thFloat]));
      SetStatus('抓取价格并比较阈值…');
      r := FFacade.ExtractUrl(url, C_PRODUCT_RULES);
      AppendLog('extract：' + r.Summary);
      ok := r.Ok and (r.RowCount > 0);
      cheap := 0; above := 0; cheapTitle := ''; cheapPrice := '';
      pence := 0; cheapPence := MaxInt;
      if ok then
      begin
        root := CollyParseText(r.DataJson);
        rows := root.A['rows'];
        csv := 'title,price,status,threshold,link'#13#10;
        if rows <> nil then
          for i := 0 to rows.Count - 1 do
          begin
            mp := rows.O[i].O['map'];
            pstr := mp.S['price'];
            digits := '';
            for k := 1 to Length(pstr) do
              if pstr[k] in ['0'..'9', '.'] then digits := digits + pstr[k];
            digits := StringReplace(digits, '.', '', [rfReplaceAll]);
            Val(digits, pence, code);
            if code <> 0 then pence := 0;
            if pence <= thPence then
            begin
              Inc(cheap);
              line := 'LOW   ';
              if pence < cheapPence then
              begin
                cheapPence := pence;
                cheapTitle := mp.S['title'];
                cheapPrice := mp.S['price'];
              end;
            end
            else
            begin
              Inc(above);
              line := 'ABOVE ';
            end;
            AppendLog(Format('%s %s | %s', [line, mp.S['title'], mp.S['price']]));
            csv := csv + CsvQuote(mp.S['title']) + ',' + CsvQuote(mp.S['price']) + ',' +
              Trim(line) + ',' + FloatToStr(thFloat) + ',' + CsvQuote(mp.S['link']) + #13#10;
          end;
        CapWriteText(ExtractFilePath(ParamStr(0)) + 'price_alerts.csv', csv);
        if cheapTitle = '' then cheapTitle := '(无)';
        FLastSummary := Format('低于阈值 %d 条 / 高于 %d 条；最便宜：%s %s', [cheap, above, cheapTitle, cheapPrice]);
        AppendLog('已导出 price_alerts.csv');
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
