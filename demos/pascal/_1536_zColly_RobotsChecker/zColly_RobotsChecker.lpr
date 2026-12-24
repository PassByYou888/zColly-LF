program zColly_RobotsChecker;
{ _1536_zColly_RobotsChecker - LCL GUI application demo for zColly-LF. }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

uses
  Interfaces, Forms, zCollyRobotsChecker.Form;

begin
  Application.Scaled := True;
  Application.Title := 'zColly-LF Robots Checker';
  Application.Initialize;
  Application.CreateForm(TfrmCollyRobotsChecker, frmCollyRobotsChecker);
  Application.Run;
end.
