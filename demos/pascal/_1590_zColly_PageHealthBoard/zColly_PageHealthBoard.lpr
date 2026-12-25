program zColly_PageHealthBoard;
{ _1590_zColly_PageHealthBoard - LCL GUI application demo for zColly-LF. }
{$mode delphi}{$H+}{$CODEPAGE UTF8}

uses
  Interfaces, Forms, zCollyPageHealthBoard.Form;

begin
  Application.Scaled := False;
  Application.Title := 'zColly-LF Page Health Board';
  Application.Initialize;
  Application.CreateForm(TfrmCollyPageHealthBoard, frmCollyPageHealthBoard);
  Application.Run;
end.
