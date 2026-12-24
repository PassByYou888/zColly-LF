unit zCollyRobotsChecker.Form;
{ robots.txt 合规检查器 - robots.txt 合规检查器：读取规则并逐条判定 URL 是否允许抓取。 }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

interface

uses
  SysUtils, Classes, Controls, Forms, StdCtrls, ExtCtrls, Graphics, Dialogs,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib,
  Colly.Types, Colly.Json, Colly.Protocol, Colly.Facade, CollyDemo.Kit;

type
  TfrmCollyRobotsChecker = class(TForm)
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
  frmCollyRobotsChecker: TfrmCollyRobotsChecker;

implementation

const
  C_PRODUCT_RULES = '{"row_selector":"article.product_pod","fields":[{"name":"title","selector":"h3 a","attr":"title"},{"name":"price","selector":"p.price_color"},{"name":"availability","selector":"p.instock.availability"},{"name":"link","selector":"h3 a","attr":"href"}]}';
  C_QUOTE_RULES = '{"row_selector":"div.quote","fields":[{"name":"text","selector":"span.text"},{"name":"author","selector":"small.author"},{"name":"tags","selector":"a.tag","all":true}]}';

{$R *.lfm}

procedure TfrmCollyRobotsChecker.AppendLog(const S: string);
begin
  if memLog <> nil then memLog.Lines.Add(S);
  if FLog <> nil then begin
    FLog.Add(FormatDateTime('yyyy-mm-dd hh:nn:ss', Now) + ' ' + S);
    if FLogPath <> '' then try FLog.SaveToFile(FLogPath); except end;
  end;
end;

procedure TfrmCollyRobotsChecker.SetStatus(const S: string);
begin
  if lblStatus <> nil then lblStatus.Caption := S;
  Application.ProcessMessages;
end;

procedure TfrmCollyRobotsChecker.FormCreate(Sender: TObject);
begin
  FAuto := HasCmd('auto'); FRunning := False; FLastOk := False; FLastSummary := '';
  FBase := CmdValue('base', '');
  FJsonPath := CmdValue('json', CapSideFile('result.json'));
  FLogPath := CmdValue('log', CapSideFile('run.log'));
  FShotPath := CmdValue('shot', CapSideFile('screen.png'));
  FLog := TStringList.Create;
  edtInput1.Text := CmdValue('url', 'https://www.python.org/');
  edtInput2.Text := CmdValue('extra', '/search,/webstats/,/~guido/orlijn/');
  if FBase = '' then FBase := ExtractFileDir(ExtractFileDir(ParamStr(0)));
  FFacade := TCollyFacade.Create(FBase, COLLY_DEFAULT_ENDPOINT, True);
  AppendLog('robots.txt 合规检查器 已启动；端点 ipc:colly；基目录 ' + FBase);
  if FAuto then begin tmrAuto.Enabled := True; SetStatus('自动模式：准备执行…'); end
  else SetStatus('就绪：输入站点与测试路径后开始检查');
end;

procedure TfrmCollyRobotsChecker.FormDestroy(Sender: TObject);
begin
  if FFacade <> nil then FFacade.Free;
  if FLog <> nil then FLog.Free;
end;

procedure TfrmCollyRobotsChecker.tmrAutoTimer(Sender: TObject);
begin
  tmrAuto.Enabled := False;
  RunWork;
  Application.ProcessMessages; Sleep(500); Application.ProcessMessages;
  SaveEvidence;
  Close;
end;

procedure TfrmCollyRobotsChecker.btnRunClick(Sender: TObject);
begin
  if not FRunning then RunWork;
end;

procedure TfrmCollyRobotsChecker.SaveEvidence;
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

function TfrmCollyRobotsChecker.RunWork: Boolean;
var
  url, extra: string;
  r: TCollyResult;
  ok: Boolean;
  root: TZ_JsonObject; rules, checks: TZ_JsonArray; obj: TZ_JsonObject;
  i, k, start, nAllowed, nBlocked: Integer; base, tmp, part, params, arr, rep: string;
begin
  Result := False;
  if FRunning then Exit;
  FRunning := True; btnRun.Enabled := False;
  try
    try
      url := Trim(edtInput1.Text);
      extra := Trim(edtInput2.Text);
      FLastOk := False; FLastSummary := '';
      AppendLog('--- robots.txt 合规检查器：' + url);
      SetStatus('连接 zColly-LF 服务…');
      if not FFacade.EnsureService then
      begin
        AppendLog('服务不可用：' + FFacade.LastMessage.Text);
        FLastSummary := '服务不可用'; SetStatus('失败：服务不可用'); Exit;
      end;

      base := url;
      if base[Length(base)] <> '/' then base := base + '/';
      arr := '';
      tmp := extra + ',';
      start := 1;
      for k := 1 to Length(tmp) do
        if tmp[k] = ',' then
        begin
          part := Trim(Copy(tmp, start, k - start));
          if part <> '' then
          begin
            while (part <> '') and (part[1] = '/') do Delete(part, 1, 1);
            if arr <> '' then arr := arr + ',';
            arr := arr + '"' + CollyJsonEscape(base + part) + '"';
          end;
          start := k + 1;
        end;
      params := '{"url":"' + CollyJsonEscape(url) + '","urls_to_test":[' + arr + ']}';
      AppendLog('robots 检查：' + base);
      SetStatus('读取 robots.txt 并判定路径…');
      r := FFacade.Robots(params);
      AppendLog('robots：' + r.Summary);
      ok := r.Ok and r.Found;
      nAllowed := 0; nBlocked := 0;
      if ok then
      begin
        root := CollyParseText(r.DataJson);
        rep := 'Robots URL: ' + root.S['robots_url'] + #13#10;
        rep := rep + 'HTTP: ' + IntToStr(root.I['status']) + #13#10;
        rules := root.A['rules'];
        rep := rep + '规则数: ' + IntToStr(rules.Count) + #13#10;
        if rules <> nil then
          for i := 0 to rules.Count - 1 do
          begin
            obj := rules.O[i];
            if obj.B['allow'] then rep := rep + '  ALLOW ' + obj.S['path'] + '  (agent ' + obj.S['agent'] + ')'#13#10
            else rep := rep + '  DISALLOW ' + obj.S['path'] + '  (agent ' + obj.S['agent'] + ')'#13#10;
          end;
        checks := root.A['checked'];
        if checks <> nil then
          for i := 0 to checks.Count - 1 do
          begin
            obj := checks.O[i];
            if obj.B['allowed'] then
            begin
              Inc(nAllowed);
              AppendLog('[允许] ' + obj.S['url'] + ' | ' + obj.S['rule']);
            end
            else
            begin
              Inc(nBlocked);
              AppendLog('[禁止] ' + obj.S['url'] + ' | ' + obj.S['rule']);
            end;
            rep := rep + obj.S['url'] + ' => allowed=' + BoolWord(obj.B['allowed']) + ' rule=' + obj.S['rule'] + #13#10;
          end;
        AppendLog(Copy(rep, 1, 3000));
        CapWriteText(ExtractFilePath(ParamStr(0)) + 'robots_report.txt', rep);
        FLastSummary := Format('找到 %d 条规则；测试允许 %d 条，禁止 %d 条', [rules.Count, nAllowed, nBlocked]);
      end else FLastSummary := '未找到 robots.txt 或请求失败：' + r.Summary.Text;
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
