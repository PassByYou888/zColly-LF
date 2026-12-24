program zColly_ContactExtractor;
{ _1538_zColly_ContactExtractor - LCL GUI application demo for zColly-LF. }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

uses
  Interfaces, Forms, zCollyContactExtractor.Form;

begin
  Application.Scaled := True;
  Application.Title := 'zColly-LF Contact & Asset Extractor';
  Application.Initialize;
  Application.CreateForm(TfrmCollyContactExtractor, frmCollyContactExtractor);
  Application.Run;
end.
