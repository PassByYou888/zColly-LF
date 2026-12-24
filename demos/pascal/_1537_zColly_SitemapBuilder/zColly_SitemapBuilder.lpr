program zColly_SitemapBuilder;
{ _1537_zColly_SitemapBuilder - LCL GUI application demo for zColly-LF. }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

uses
  Interfaces, Forms, zCollySitemapBuilder.Form;

begin
  Application.Scaled := True;
  Application.Title := 'zColly-LF Sitemap Builder';
  Application.Initialize;
  Application.CreateForm(TfrmCollySitemapBuilder, frmCollySitemapBuilder);
  Application.Run;
end.
