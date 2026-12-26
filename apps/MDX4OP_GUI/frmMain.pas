unit frmMain;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls,
  ComCtrls, ExtCtrls, TypInfo, untSysExScanner, untYamaha4OPSysEx;

type
  TMainForm = class(TForm)
  private
    FOpen: TButton;
    FAnalyze: TButton;
    FPath: TEdit;
    FLog: TMemo;
    procedure OpenClick(Sender: TObject);
    procedure AnalyzeClick(Sender: TObject);
  public
    constructor Create(AOwner: TComponent); override;
  end;

var MainForm: TMainForm;

implementation

{$R *.lfm}

constructor TMainForm.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Caption := 'MDX Tool 4OP - Next Generation';
  Width := 900;
  Height := 620;
  Position := poScreenCenter;

  FPath := TEdit.Create(Self);
  FPath.Parent := Self;
  FPath.SetBounds(12, 12, 690, 28);
  FPath.Anchors := [akLeft, akTop, akRight];

  FOpen := TButton.Create(Self);
  FOpen.Parent := Self;
  FOpen.Caption := 'Browse...';
  FOpen.SetBounds(712, 10, 160, 30);
  FOpen.Anchors := [akTop, akRight];
  FOpen.OnClick := @OpenClick;

  FAnalyze := TButton.Create(Self);
  FAnalyze.Parent := Self;
  FAnalyze.Caption := 'Analyze';
  FAnalyze.SetBounds(12, 52, 140, 32);
  FAnalyze.OnClick := @AnalyzeClick;

  FLog := TMemo.Create(Self);
  FLog.Parent := Self;
  FLog.SetBounds(12, 96, 860, 480);
  FLog.Anchors := [akLeft, akTop, akRight, akBottom];
  FLog.ScrollBars := ssAutoBoth;
  FLog.WordWrap := False;
end;

procedure TMainForm.OpenClick(Sender: TObject);
var D: TOpenDialog;
begin
  D := TOpenDialog.Create(Self);
  try
    D.Filter := 'SysEx and MIDI files|*.syx;*.mid;*.midi;*.bin;*.*|All files|*.*';
    if D.Execute then FPath.Text := D.FileName;
  finally
    D.Free;
  end;
end;

procedure TMainForm.AnalyzeClick(Sender: TObject);
var
  S: TFileStream;
  Frames: TSysExFrames;
  Dumps: TYamaha4OPDumps;
  I: Integer;
begin
  FLog.Clear;
  if not FileExists(FPath.Text) then
  begin
    FLog.Lines.Add('Select an existing file first.');
    Exit;
  end;
  S := TFileStream.Create(FPath.Text, fmOpenRead or fmShareDenyNone);
  try
    ScanSysEx(S, Frames, True);
    ScanYamaha4OP(S, Dumps, True);
    FLog.Lines.Add('File: ' + ExpandFileName(FPath.Text));
    FLog.Lines.Add('Bytes: ' + IntToStr(S.Size));
    FLog.Lines.Add('SysEx frames: ' + IntToStr(Length(Frames)));
    for I := 0 to High(Frames) do
      FLog.Lines.Add(Format('Frame %d: offset=%d length=%d terminated=%s seven-bit=%s',
        [I + 1, Frames[I].Offset, Frames[I].Length,
         BoolToStr(Frames[I].Terminated, True),
         BoolToStr(Frames[I].SevenBitData, True)]));

    FLog.Lines.Add('');
    FLog.Lines.Add('Yamaha 4-OP structures: ' + IntToStr(Length(Dumps)));
    for I := 0 to High(Dumps) do
      FLog.Lines.Add(Format('offset=%d format=$%.2x channel=%d data=%d status=%s: %s',
        [Dumps[I].Offset, Dumps[I].FormatByte, Dumps[I].Channel,
         Dumps[I].DeclaredDataLength,
         GetEnumName(TypeInfo(TYamaha4OPParseStatus), Ord(Dumps[I].Status)),
         Dumps[I].Detail]));
  finally
    S.Free;
  end;
end;

end.
