program zColly_SeoInspector;
{ _1535_zColly_SeoInspector - LCL GUI application demo for zColly-LF. }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

uses
  Interfaces, Forms, zCollySeoInspector.Form;

begin
  Application.Scaled := True;
  Application.Title := 'zColly-LF SEO Inspector';
  Application.Initialize;
  Application.CreateForm(TfrmCollySeoInspector, frmCollySeoInspector);
  Application.Run;
end.
