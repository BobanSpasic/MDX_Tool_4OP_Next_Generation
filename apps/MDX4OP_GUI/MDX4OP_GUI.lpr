program MDX4OP_GUI;

{$mode objfpc}{$H+}

uses Interfaces, Forms, frmMain;

begin
  RequireDerivedFormResource := True;
  Application.Initialize;
  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
end.
