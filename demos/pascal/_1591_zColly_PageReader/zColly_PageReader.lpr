program zColly_PageReader;
{ _1591_zColly_PageReader - LCL GUI application demo for zColly-LF. }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

uses
  Interfaces, Forms, zCollyPageReader.Form;

begin
  Application.Scaled := False;
  Application.Title := 'zColly-LF Page Reader';
  Application.Initialize;
  Application.CreateForm(TfrmCollyPageReader, frmCollyPageReader);
  Application.Run;
end.
