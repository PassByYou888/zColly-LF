program zColly_PaginationHarvester;
{ _1533_zColly_PaginationHarvester - LCL GUI application demo for zColly-LF. }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

uses
  Interfaces, Forms, zCollyPaginationHarvester.Form;

begin
  Application.Scaled := True;
  Application.Title := 'zColly-LF Pagination Harvester';
  Application.Initialize;
  Application.CreateForm(TfrmCollyPaginationHarvester, frmCollyPaginationHarvester);
  Application.Run;
end.
