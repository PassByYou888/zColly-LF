program zColly_CatalogCollector;
{ _1530_zColly_CatalogCollector - LCL GUI application demo for zColly-LF. }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

uses
  Interfaces, Forms, zCollyCatalogCollector.Form;

begin
  Application.Scaled := True;
  Application.Title := 'zColly-LF Catalog Collector';
  Application.Initialize;
  Application.CreateForm(TfrmCollyCatalogCollector, frmCollyCatalogCollector);
  Application.Run;
end.
