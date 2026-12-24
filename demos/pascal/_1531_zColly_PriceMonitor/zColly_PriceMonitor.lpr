program zColly_PriceMonitor;
{ _1531_zColly_PriceMonitor - LCL GUI application demo for zColly-LF. }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

uses
  Interfaces, Forms, zCollyPriceMonitor.Form;

begin
  Application.Scaled := True;
  Application.Title := 'zColly-LF Price Monitor';
  Application.Initialize;
  Application.CreateForm(TfrmCollyPriceMonitor, frmCollyPriceMonitor);
  Application.Run;
end.
