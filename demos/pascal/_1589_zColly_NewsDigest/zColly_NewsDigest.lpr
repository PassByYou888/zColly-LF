program zColly_NewsDigest;
{ _1589_zColly_NewsDigest - LCL GUI application demo for zColly-LF. }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

uses
  Interfaces, Forms, zCollyNewsDigest.Form;

begin
  Application.Scaled := False;
  Application.Title := 'zColly-LF News Digest';
  Application.Initialize;
  Application.CreateForm(TfrmCollyNewsDigest, frmCollyNewsDigest);
  Application.Run;
end.
