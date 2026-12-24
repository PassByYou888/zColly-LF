program zColly_PoliteBench;
{ _1539_zColly_PoliteBench - LCL GUI application demo for zColly-LF. }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

uses
  Interfaces, Forms, zCollyPoliteBench.Form;

begin
  Application.Scaled := True;
  Application.Title := 'zColly-LF Polite Crawl Bench';
  Application.Initialize;
  Application.CreateForm(TfrmCollyPoliteBench, frmCollyPoliteBench);
  Application.Run;
end.
