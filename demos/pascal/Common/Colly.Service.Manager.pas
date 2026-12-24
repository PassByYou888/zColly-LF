unit Colly.Service.Manager;
{ ============================================================================
  Colly.Service.Manager - locate, start and stop the Python zColly-LF service.

      Mgr := TCollyServiceManager.Create(CollyDefaultServiceConfig(''));
      try
        if not Mgr.EnsureRunning(Msg) then ShowError(Msg);
      finally
        Mgr.Free;
      end;

  The manager resolves colly_lf_service.py from the demo directory, its
  parents, COLLY_LF_ROOT, launches it hidden with TShellRunner, streams
  stdout/stderr into LogFile; and polls Colly.info until the App answers.
  StopService asks Colly.shutdown and waits for exit.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes, SyncObjs,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib, Z.ListEngine,
  Z.ShellRunner, lingofuse_import, lingofuse_helper,
  Colly.Types, Colly.Json, Colly.Protocol, Colly.Client;

type
  TCollyServiceConfig = record
    PythonExe: string;
    ScriptPath: string;
    ConfigPath: string;
    Endpoint: string;
    LogFile: string;
    StartupTimeoutMs: Integer;
    SearchNote: string;
    function CommandLine: string;
  end;

function CollyExeDir: string;
function CollyDefaultServiceConfig(const BaseDir: string = '';
  const Endpoint: string = Colly_DEFAULT_ENDPOINT;
  const LogFile: string = ''): TCollyServiceConfig;

type
  TCollyServiceManager = class(TCore_Object)
  private
    FCfg: TCollyServiceConfig;
    FRunner: TShellRunner;
    FProbe: TCollyClient;
    FStartedByUs: Boolean;
    FLaunchCount: Integer;
    FLastMessage: TPascalString;
    FServiceExitCode: Cardinal;
    FSawExit: Boolean;
    FLogLock: TCritical;
    FTrace: TListPascalString;
    procedure DoRunnerLine(Sender: TShellRunner; const Line: TPascalString; const IsError: Boolean);
    procedure DoRunnerExit(Sender: TShellRunner; const ExitCode: Cardinal);
    procedure AppendServiceLog(const Line: TPascalString);
    function ProbeAlive(WaitMs: Integer): Boolean;
    function RunnerAlive: Boolean;
  public
    constructor Create(const Cfg: TCollyServiceConfig);
    destructor Destroy; override;
    function IsAlive: Boolean;
    function Attach(out Msg: TPascalString): Boolean;
    function EnsureRunning(out Msg: TPascalString): Boolean;
    function StartProcess: Boolean;
    function StopService(TimeoutMs: Integer = 15000): Boolean;
    procedure Trace(const S: string);
    property Config_: TCollyServiceConfig read FCfg;
    property StartedByUs: Boolean read FStartedByUs;
    property ProcessRunning: Boolean read RunnerAlive;
    property ServiceExitCode: Cardinal read FServiceExitCode;
    property LastMessage: TPascalString read FLastMessage;
    property LaunchCount: Integer read FLaunchCount;
    property TraceLines: TListPascalString read FTrace;
  end;

implementation

{$IFDEF MSWINDOWS}
uses
  {$IFDEF FPC}Windows{$ELSE}Winapi.Windows{$ENDIF};
{$ENDIF}

function NowMs64: UInt64;
begin
{$IFDEF MSWINDOWS}
  Result := UInt64(GetTickCount64);
{$ELSE}
  Result := UInt64(Trunc(Now * 86400000));
{$ENDIF}
end;

function StripSlash(const P: string): string;
begin
  Result := P;
  while (Length(Result) > 1) and (Result[Length(Result)] in ['\', '/']) do
    Delete(Result, Length(Result), 1);
end;

function CollyExeDir: string;
begin
  Result := StripSlash(ExtractFileDir(ParamStr(0)));
end;

function FileExistsSimple(const P: string): Boolean;
begin
  Result := (P <> '') and FileExists(P);
end;

function EnvVarValue(const Name: string): string;
{$IFDEF MSWINDOWS}
var
  buf: array[0..2047] of WideChar;
  n: DWORD;
  ws: WideString;
begin
  Result := '';
  ws := WideString(Name);
  n := GetEnvironmentVariableW(PWideChar(ws), @buf[0], Length(buf));
  if (n > 0) and (n < DWORD(Length(buf))) then
    begin
      buf[n] := #0;
      Result := UTF8Encode(WideString(@buf[0]));
    end;
end;
{$ELSE}
begin
  Result := GetEnvironmentVariable(Name);
end;
{$ENDIF}

function PathJoin(const A, B: string): string;
begin
  if A = '' then
    Exit(B);
  Result := StripSlash(A) + PathDelim + B;
end;

function FindScript(const BaseDir: string; out Note: string): string;
var
  d, cand: string;
  i: Integer;
  tried: string;
begin
  tried := '';
  d := BaseDir;
  for i := 0 to 6 do
    begin
      cand := PathJoin(d, 'colly_lf_service.py');
      tried := tried + cand + '; ';
      if FileExistsSimple(cand) then
        begin
          Note := 'script found: ' + cand;
          Exit(cand);
        end;
      if d = '' then
        Break;
      cand := ExtractFileDir(d);
      if cand = d then
        Break;
      d := cand;
    end;
  d := EnvVarValue('COLLY_LF_ROOT');
  if d <> '' then
    begin
      cand := PathJoin(d, 'colly_lf_service.py');
      tried := tried + cand + '; ';
      if FileExistsSimple(cand) then
        begin
          Note := 'script found via COLLY_LF_ROOT: ' + cand;
          Exit(cand);
        end;
    end;
  Note := 'colly_lf_service.py not found; tried: ' + tried;
  Result := '';
end;

function FindPython(const RootDir: string; out Note: string): string;
var
  cand: string;
  tried: string;
  d: string;
  sysDrive: string;
  candidates: array of string;
  i: Integer;
begin
  tried := '';
  d := EnvVarValue('COLLY_LF_SERVICE_PYTHON');
  if d <> '' then
    begin
      tried := tried + d + '; ';
      if FileExistsSimple(d) then
        begin
          Note := 'python from COLLY_LF_SERVICE_PYTHON: ' + d;
          Exit(d);
        end;
    end;
  SetLength(candidates, 7);
  sysDrive := EnvVarValue('SystemDrive');
  candidates[0] := sysDrive + '\Python314\python.exe';
  candidates[1] := sysDrive + '\Python313\python.exe';
  candidates[2] := sysDrive + '\Python312\python.exe';
  candidates[3] := sysDrive + '\Python311\python.exe';
  candidates[4] := PathJoin(RootDir, 'venv\Scripts\python.exe');
  candidates[5] := PathJoin(RootDir, '.venv\Scripts\python.exe');
  candidates[6] := PathJoin(RootDir, 'envs\colly\Scripts\python.exe');
  for i := 0 to High(candidates) do
    begin
      cand := candidates[i];
      tried := tried + cand + '; ';
      if FileExistsSimple(cand) then
        begin
          Note := 'python found: ' + cand;
          Exit(cand);
        end;
    end;
  Note := 'python.exe not found; tried: ' + tried;
  Result := '';
end;

function CollyDefaultServiceConfig(const BaseDir, Endpoint, LogFile: string): TCollyServiceConfig;
var
  base, root, note: string;
begin
  FillChar(Result, SizeOf(Result), 0);
  if BaseDir <> '' then
    base := BaseDir
  else
    base := CollyExeDir;
  Result.ScriptPath := FindScript(base, note);
  Result.SearchNote := note;
  if Result.ScriptPath <> '' then
    root := ExtractFileDir(Result.ScriptPath)
  else
    root := base;
  Result.PythonExe := FindPython(root, note);
  Result.SearchNote := Result.SearchNote + ' | ' + note;
  if Result.ScriptPath <> '' then
    begin
      if FileExists(PathJoin(root, 'config\service.json')) then
        Result.ConfigPath := PathJoin(root, 'config\service.json');
    end;
  Result.Endpoint := Endpoint;
  if LogFile <> '' then
    Result.LogFile := LogFile
  else
    Result.LogFile := PathJoin(base, 'colly_service.log');
  Result.StartupTimeoutMs := Colly_TIMEOUT_STARTUP_MS;
end;

function TCollyServiceConfig.CommandLine: string;
var
  cmd: string;
begin
  cmd := '"' + PythonExe + '" -X utf8 "' + ScriptPath + '"';
  if ConfigPath <> '' then
    cmd := cmd + ' --config "' + ConfigPath + '"';
  if Endpoint <> '' then
    cmd := cmd + ' --endpoint ' + Endpoint;
  Result := cmd;
end;

constructor TCollyServiceManager.Create(const Cfg: TCollyServiceConfig);
begin
  inherited Create;
  FCfg := Cfg;
  FLogLock := TCritical.Create;
  FTrace := TListPascalString.Create;
  FStartedByUs := False;
  FLaunchCount := 0;
  FServiceExitCode := 0;
  FSawExit := False;
  FProbe := TCollyClient.Create(FCfg.Endpoint, Colly_SERVICE_APP_NAME);
end;

destructor TCollyServiceManager.Destroy;
begin
  if FStartedByUs then
    StopService(10000);
  if FProbe <> nil then
    DisposeObject(FProbe);
  DisposeObject(FTrace);
  DisposeObject(FLogLock);
  inherited Destroy;
end;

procedure TCollyServiceManager.Trace(const S: string);
begin
  FLastMessage := TPascalString(S);
  if FTrace <> nil then
    FTrace.Add(TPascalString(S));
end;

procedure TCollyServiceManager.AppendServiceLog(const Line: TPascalString);
var
  fh: TextFile;
  p: string;
begin
  p := FCfg.LogFile;
  if p = '' then
    Exit;
  FLogLock.Acquire;
  try
    try
      AssignFile(fh, p);
      if FileExists(p) then
        Append(fh)
      else
        Rewrite(fh);
      WriteLn(fh, Line.Text);
      CloseFile(fh);
    except
    end;
  finally
    FLogLock.Release;
  end;
end;

procedure TCollyServiceManager.DoRunnerLine(Sender: TShellRunner;
  const Line: TPascalString; const IsError: Boolean);
begin
  if IsError then
    AppendServiceLog('[stderr] ' + Line)
  else
    AppendServiceLog('[stdout] ' + Line);
end;

procedure TCollyServiceManager.DoRunnerExit(Sender: TShellRunner; const ExitCode: Cardinal);
begin
  FSawExit := True;
  FServiceExitCode := ExitCode;
  AppendServiceLog('[exit] code=' + IntToStr(ExitCode));
end;

function TCollyServiceManager.RunnerAlive: Boolean;
begin
  Result := (FRunner <> nil) and FRunner.Running;
end;

function TCollyServiceManager.ProbeAlive(WaitMs: Integer): Boolean;
begin
  Result := False;
  if FProbe = nil then
    Exit;
  try
    Result := FProbe.ServicePresent(WaitMs);
  except
    Result := False;
  end;
end;

function TCollyServiceManager.IsAlive: Boolean;
begin
  Result := ProbeAlive(5000);
end;

function TCollyServiceManager.Attach(out Msg: TPascalString): Boolean;
begin
  Result := ProbeAlive(5000);
  if Result then
    Msg := 'attached to running zColly-LF service at ' + FCfg.Endpoint
  else
    Msg := 'no zColly-LF service answering at ' + FCfg.Endpoint;
  FLastMessage := Msg;
end;

function TCollyServiceManager.StartProcess: Boolean;
var
  cmd, workDir: string;
begin
  Result := False;
  if FCfg.PythonExe = '' then
    begin
      Trace('cannot start: ' + FCfg.SearchNote);
      Exit;
    end;
  if FCfg.ScriptPath = '' then
    begin
      Trace('cannot start: ' + FCfg.SearchNote);
      Exit;
    end;
  cmd := FCfg.CommandLine;
  workDir := ExtractFileDir(FCfg.ScriptPath);
  if FRunner <> nil then
    DisposeObject(FRunner);
  FRunner := nil;
  FSawExit := False;
  FServiceExitCode := 0;
  try
    FRunner := TShellRunner.Create(cmd, workDir);
    FRunner.HideWindow := True;
    FRunner.AutoShowStdOut := False;
    FRunner.AutoShowStdErr := False;
    FRunner.OnStdOutLine := DoRunnerLine;
    FRunner.OnStdErrLine := DoRunnerLine;
    FRunner.OnExit := DoRunnerExit;
    if not FRunner.Start then
      begin
        Trace('cannot start: ' + cmd + ' [' + FRunner.LastError + ']');
        Exit(False);
      end;
  except
    on E: Exception do
      begin
        Trace('cannot start: ' + cmd + ' [' + E.Message + ']');
        Exit(False);
      end;
  end;
  Inc(FLaunchCount);
  FStartedByUs := True;
  Trace('launched: ' + cmd);
  Result := True;
end;

function TCollyServiceManager.EnsureRunning(out Msg: TPascalString): Boolean;
var
  t0: UInt64;
  info: TCollyServiceInfo;
begin
  if ProbeAlive(8000) then
    begin
      Msg := 'zColly-LF service already running at ' + FCfg.Endpoint;
      FLastMessage := Msg;
      Exit(True);
    end;
  if not StartProcess then
    begin
      Msg := FLastMessage;
      Exit(False);
    end;
  t0 := NowMs64;
  repeat
    if FSawExit and (not RunnerAlive) then
      begin
        Msg := 'service exited early (code ' + IntToStr(FServiceExitCode) + '); log: ' + FCfg.LogFile;
        FLastMessage := Msg;
        Exit(False);
      end;
    if ProbeAlive(400) then
      begin
        info := FProbe.Info(Colly_TIMEOUT_INFO_MS);
        if info.Ok then
          begin
            Msg := 'zColly-LF service ready: ' + info.Summary;
            FLastMessage := Msg;
            Exit(True);
          end;
      end;
    Sleep(100);
  until (NowMs64 - t0) >= UInt64(FCfg.StartupTimeoutMs);
  Msg := 'service start timed out after ' + IntToStr(FCfg.StartupTimeoutMs) + ' ms; log: ' + FCfg.LogFile;
  FLastMessage := Msg;
  Result := False;
end;

function TCollyServiceManager.StopService(TimeoutMs: Integer): Boolean;
var
  t0: UInt64;
  asked: Boolean;
begin
  if not FStartedByUs then
    begin
      FLastMessage := 'service was not started by this manager; left running';
      Result := True;
      Exit;
    end;
  asked := False;
  if (FProbe <> nil) and CollyMeshPrepared then
    begin
      try
        asked := FProbe.Shutdown;
      except
        asked := False;
      end;
      Trace('shutdown asked=' + BoolToStr(asked, True));
    end;
  t0 := NowMs64;
  repeat
    if not RunnerAlive then
      begin
        FStartedByUs := False;
        Trace('service stopped');
        Exit(True);
      end;
    if FRunner <> nil then
      FRunner.WaitForExit(100)
    else
      Sleep(100);
  until (NowMs64 - t0) >= UInt64(TimeoutMs);
  if FRunner <> nil then
    try
      FRunner.Terminate;
      FRunner.WaitForExit(500);
    except
    end;
  if not RunnerAlive then
    begin
      FStartedByUs := False;
      Trace('service stopped (terminated after timeout)');
      Exit(True);
    end;
  FLastMessage := 'service still running after ' + IntToStr(TimeoutMs) + ' ms';
  Result := False;
end;

end.

