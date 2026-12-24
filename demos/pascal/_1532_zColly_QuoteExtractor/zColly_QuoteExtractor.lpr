program zColly_QuoteExtractor;
{ _1532_zColly_QuoteExtractor - LCL GUI application demo for zColly-LF. }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

uses
  Interfaces, Forms, zCollyQuoteExtractor.Form;

begin
  Application.Scaled := True;
  Application.Title := 'zColly-LF Quote Extractor';
  Application.Initialize;
  Application.CreateForm(TfrmCollyQuoteExtractor, frmCollyQuoteExtractor);
  Application.Run;
end.
