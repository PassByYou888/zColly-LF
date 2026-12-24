program zColly_SiteMapper;
{ _1529_zColly_SiteMapper - LCL GUI application demo for zColly-LF. }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

uses
  Interfaces, Forms, zCollySiteMapper.Form;

begin
  Application.Scaled := True;
  Application.Title := 'zColly-LF Site Mapper';
  Application.Initialize;
  Application.CreateForm(TfrmCollySiteMapper, frmCollySiteMapper);
  Application.Run;
end.
