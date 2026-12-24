program zColly_LinkAuditor;
{ _1534_zColly_LinkAuditor - LCL GUI application demo for zColly-LF. }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

uses
  Interfaces, Forms, zCollyLinkAuditor.Form;

begin
  Application.Scaled := True;
  Application.Title := 'zColly-LF Link Auditor';
  Application.Initialize;
  Application.CreateForm(TfrmCollyLinkAuditor, frmCollyLinkAuditor);
  Application.Run;
end.
