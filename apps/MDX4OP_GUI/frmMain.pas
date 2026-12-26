unit frmMain;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls,
  ComCtrls, ExtCtrls, TypInfo, untSysExScanner, untYamaha4OPSysEx,
  untYamaha4OPValidation, untYamaha4OPProfiles, unt4OPVoice, unt4OPBank,
  untSafeFileUtils, untYamaha4OPRepair;

type
  TMainForm = class(TForm)
  private
    FOpen: TButton;
    FAnalyze: TButton;
    FListBank: TButton;
    FSplitBank: TButton;
    FJoinBank: TButton;
    FRepair: TButton;
    FNormalize: TButton;
    FPath: TEdit;
    FModel: TComboBox;
    FLog: TMemo;
    procedure OpenClick(Sender: TObject);
    procedure AnalyzeClick(Sender: TObject);
    procedure ListBankClick(Sender: TObject);
    procedure SplitBankClick(Sender: TObject);
    procedure JoinBankClick(Sender: TObject);
    procedure RepairClick(Sender: TObject);
    procedure NormalizeClick(Sender: TObject);
    function SelectedModel: TYamaha4OPModel;
    function TryLoadBank(AStream: TMemoryStream; ABank: T4OPBankContainer): Boolean;
    function LoadVoiceStrict(AStream: TMemoryStream;
      AVoice: T4OPVoiceContainer): Boolean;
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
  Width := 1060;
  Height := 760;
  Position := poScreenCenter;

  FPath := TEdit.Create(Self);
  FPath.Parent := Self;
  FPath.SetBounds(12, 12, 700, 28);
  FPath.Anchors := [akLeft, akTop, akRight];

  FOpen := TButton.Create(Self);
  FOpen.Parent := Self;
  FOpen.Caption := 'Browse...';
  FOpen.SetBounds(722, 10, 120, 30);
  FOpen.Anchors := [akTop, akRight];
  FOpen.OnClick := @OpenClick;

  FModel := TComboBox.Create(Self);
  FModel.Parent := Self;
  FModel.SetBounds(852, 10, 190, 30);
  FModel.Anchors := [akTop, akRight];
  FModel.Style := csDropDownList;
  FModel.Items.Add('DX21');
  FModel.Items.Add('TX81Z');
  FModel.Items.Add('DX11');
  FModel.Items.Add('V50');
  FModel.ItemIndex := 3;

  FAnalyze := TButton.Create(Self);
  FAnalyze.Parent := Self;
  FAnalyze.Caption := 'Analyze';
  FAnalyze.SetBounds(12, 52, 120, 32);
  FAnalyze.OnClick := @AnalyzeClick;

  FListBank := TButton.Create(Self);
  FListBank.Parent := Self;
  FListBank.Caption := 'List bank voices';
  FListBank.SetBounds(142, 52, 150, 32);
  FListBank.OnClick := @ListBankClick;

  FSplitBank := TButton.Create(Self);
  FSplitBank.Parent := Self;
  FSplitBank.Caption := 'Split bank...';
  FSplitBank.SetBounds(302, 52, 130, 32);
  FSplitBank.OnClick := @SplitBankClick;

  FJoinBank := TButton.Create(Self);
  FJoinBank.Parent := Self;
  FJoinBank.Caption := 'Join voices...';
  FJoinBank.SetBounds(442, 52, 130, 32);
  FJoinBank.OnClick := @JoinBankClick;

  FLog := TMemo.Create(Self);
  FLog.Parent := Self;
  FRepair := TButton.Create(Self);
  FRepair.Parent := Self;
  FRepair.Caption := 'Repair checksums...';
  FRepair.SetBounds(12, 92, 150, 32);
  FRepair.OnClick := @RepairClick;

  FNormalize := TButton.Create(Self);
  FNormalize.Parent := Self;
  FNormalize.Caption := 'Normalize V50...';
  FNormalize.SetBounds(172, 92, 150, 32);
  FNormalize.OnClick := @NormalizeClick;

  FLog.SetBounds(12, 136, 1030, 580);
  FLog.Anchors := [akLeft, akTop, akRight, akBottom];
  FLog.ScrollBars := ssAutoBoth;
  FLog.WordWrap := False;
end;

function TMainForm.SelectedModel: TYamaha4OPModel;
begin
  case FModel.ItemIndex of
    0: Result := ymDX21;
    1: Result := ymTX81Z;
    2: Result := ymDX11;
  else
    Result := ymV50;
  end;
end;

function TMainForm.TryLoadBank(AStream: TMemoryStream;
  ABank: T4OPBankContainer): Boolean;
var
  Dumps: TYamaha4OPDumps;
  I: Integer;
begin
  Result := False;
  ScanYamaha4OP(AStream, Dumps, True);
  for I := 0 to High(Dumps) do
    if (Dumps[I].Kind = ydkVMEM) and (Dumps[I].Status = ypsValid) then
      if ABank.TryLoadBankFromStream(AStream, Dumps[I].Offset + 6) then
        Exit(True);
  if AStream.Size = 4096 then
    Result := ABank.TryLoadBankFromStream(AStream, 0);
end;

function TMainForm.LoadVoiceStrict(AStream: TMemoryStream;
  AVoice: T4OPVoiceContainer): Boolean;
var
  Dumps: TYamaha4OPDumps;
  I: Integer;
  HasVCED: Boolean;
begin
  Result := False;
  HasVCED := False;
  ScanYamaha4OP(AStream, Dumps, True);
  for I := 0 to High(Dumps) do
  begin
    if Dumps[I].Status <> ypsValid then Exit;
    if Dumps[I].Kind = ydkVCED then HasVCED := True;
    if (Dumps[I].Kind = ydkUniversalExtension) and
       not ((Dumps[I].ExtensionID = 'LM  8976AE') or
            (Dumps[I].ExtensionID = 'LM  8023AE') or
            (Dumps[I].ExtensionID = 'LM  8073AE')) then Exit;
  end;
  if not HasVCED then Exit;
  Result := AVoice.Load_Voice_FromStream(AStream, 0);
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
  Report: TStringList;
  I, J: Integer;
begin
  FLog.Clear;
  if not FileExists(FPath.Text) then
  begin
    FLog.Lines.Add('Select an existing file first.');
    Exit;
  end;
  S := TFileStream.Create(FPath.Text, fmOpenRead or fmShareDenyNone);
  Report := TStringList.Create;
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
    begin
      FLog.Lines.Add(Format('offset=%d format=$%.2x channel=%d data=%d status=%s: %s',
        [Dumps[I].Offset, Dumps[I].FormatByte, Dumps[I].Channel,
         Dumps[I].DeclaredDataLength,
         GetEnumName(TypeInfo(TYamaha4OPParseStatus), Ord(Dumps[I].Status)),
         Dumps[I].Detail]));
      if (SelectedModel = ymV50) and (Dumps[I].Kind = ydkVCED) and
         (Dumps[I].Status = ypsValid) then
      begin
        Report.Clear;
        if ValidateV50VCEDStream(S, Dumps[I].Offset, Report) then
          FLog.Lines.Add('  V50 range validation: OK')
        else
          for J := 0 to Report.Count - 1 do
            FLog.Lines.Add('  V50 range warning: ' + Report[J]);
      end;
    end;
  finally
    Report.Free;
    S.Free;
  end;
end;

procedure TMainForm.ListBankClick(Sender: TObject);
var
  S: TMemoryStream;
  Bank: T4OPBankContainer;
  I: Integer;
begin
  FLog.Clear;
  if not FileExists(FPath.Text) then
  begin
    FLog.Lines.Add('Select a bank file first.');
    Exit;
  end;
  S := TMemoryStream.Create;
  Bank := T4OPBankContainer.Create;
  try
    S.LoadFromFile(FPath.Text);
    if not TryLoadBank(S, Bank) then
    begin
      FLog.Lines.Add('No valid Yamaha 4OP VMEM bank found.');
      Exit;
    end;
    for I := 1 to 32 do
      FLog.Lines.Add(Format('%2.2d  %s', [I, Bank.GetVoiceName(I)]));
  finally
    Bank.Free;
    S.Free;
  end;
end;

procedure TMainForm.SplitBankClick(Sender: TObject);
var
  S, VoiceStream: TMemoryStream;
  Bank: T4OPBankContainer;
  Voice: T4OPVoiceContainer;
  Policy: TYamaha4OPExtensionPolicy;
  DirName, VoiceName, FileName: string;
  I: Integer;
begin
  if not FileExists(FPath.Text) then
  begin
    FLog.Lines.Add('Select a bank file first.');
    Exit;
  end;
  DirName := '';
  if not SelectDirectory('Select output directory for the 32 voices', '', DirName) then Exit;
  S := TMemoryStream.Create;
  VoiceStream := TMemoryStream.Create;
  Bank := T4OPBankContainer.Create;
  Voice := T4OPVoiceContainer.Create;
  try
    S.LoadFromFile(FPath.Text);
    if not TryLoadBank(S, Bank) then
      raise Exception.Create('No valid Yamaha 4OP VMEM bank found');
    ForceDirectories(DirName);
    Policy := GetExtensionPolicy(SelectedModel);
    FLog.Clear;
    for I := 1 to 32 do
    begin
      if not Bank.GetVoice(I, Voice) then
        raise Exception.CreateFmt('Unable to read voice %d', [I]);
      Voice.Model := SelectedModel;
      Voice.HasACED := Policy.HasACED;
      Voice.HasACED2 := Policy.HasACED2;
      Voice.HasACED3 := Policy.HasACED3;
      Voice.HasDELAY := False;
      Voice.HasEFEDS := False;
      VoiceName := Trim(Voice.GetVoiceName);
      if VoiceName = '' then VoiceName := 'Unnamed';
      FileName := IncludeTrailingPathDelimiter(DirName) +
        Format('%.2d_', [I]) + SafeFileName(VoiceName) + '.syx';
      Voice.SysExVoiceToStream(1, VoiceStream);
      VoiceStream.SaveToFile(FileName);
      FLog.Lines.Add(ExtractFileName(FileName) + '  ' + VoiceName);
    end;
    FLog.Lines.Add('Split complete. Original bank was not modified.');
  finally
    Voice.Free;
    Bank.Free;
    VoiceStream.Free;
    S.Free;
  end;
end;

procedure TMainForm.JoinBankClick(Sender: TObject);
var
  DirName, OutFile: string;
  Files: TStringList;
  Bank: T4OPBankContainer;
  Voice: T4OPVoiceContainer;
  S: TMemoryStream;
  I, Loaded: Integer;
  D: TSaveDialog;
begin
  DirName := '';
  if not SelectDirectory('Select directory containing single-voice SysEx files', '', DirName) then Exit;
  D := TSaveDialog.Create(Self);
  try
    D.Filter := 'Yamaha VMEM SysEx|*.syx|All files|*.*';
    D.FileName := 'bank.syx';
    if not D.Execute then Exit;
    OutFile := D.FileName;
  finally
    D.Free;
  end;

  Files := TStringList.Create;
  Bank := T4OPBankContainer.Create;
  Voice := T4OPVoiceContainer.Create;
  S := TMemoryStream.Create;
  try
    FindFilesRecursive(DirName, '*.syx', Files);
    for I := Files.Count - 1 downto 0 do
      if SameText(ExpandFileName(Files[I]), ExpandFileName(OutFile)) then
        Files.Delete(I);
    Files.Sort;
    if Files.Count = 0 then
      raise Exception.Create('No .syx files found in selected directory');
    Loaded := 0;
    for I := 0 to Files.Count - 1 do
    begin
      if Loaded = 32 then Break;
      S.Clear;
      S.LoadFromFile(Files[I]);
      if not LoadVoiceStrict(S, Voice) then
        raise Exception.Create('Invalid or non-4OP voice file: ' + Files[I]);
      Voice.Model := SelectedModel;
      Inc(Loaded);
      Bank.SetVoice(Loaded, Voice);
    end;
    Bank.SaveBankToSysExFile(OutFile);
    FLog.Clear;
    FLog.Lines.Add('Created: ' + ExpandFileName(OutFile));
    FLog.Lines.Add('Voices loaded: ' + IntToStr(Loaded));
    if Loaded < 32 then
      FLog.Lines.Add('Unused slots contain initialized default voices.');
  finally
    S.Free;
    Voice.Free;
    Bank.Free;
    Files.Free;
  end;
end;

procedure TMainForm.RepairClick(Sender: TObject);
var
  D: TSaveDialog;
  S, OutStream: TMemoryStream;
  Report: TStringList;
  OutFile: string;
  I: Integer;
begin
  if not FileExists(FPath.Text) then
  begin
    FLog.Lines.Add('Select a file to repair first.');
    Exit;
  end;
  D := TSaveDialog.Create(Self);
  try
    D.Filter := 'Repaired binary/SysEx|*.syx;*.bin|All files|*.*';
    D.FileName := 'repaired.syx';
    if not D.Execute then Exit;
    OutFile := D.FileName;
  finally
    D.Free;
  end;
  if SameText(ExpandFileName(FPath.Text), ExpandFileName(OutFile)) then
  begin
    FLog.Lines.Add('Input and output paths must be different.');
    Exit;
  end;

  S := TMemoryStream.Create; OutStream := TMemoryStream.Create;
  Report := TStringList.Create;
  try
    S.LoadFromFile(FPath.Text);
    if not RepairYamaha4OPChecksums(S, OutStream, Report) then
    begin
      FLog.Clear;
      FLog.Lines.Add('Repair refused; no output written.');
      for I := 0 to Report.Count - 1 do FLog.Lines.Add(Report[I]);
      Exit;
    end;
    OutStream.SaveToFile(OutFile);
    FLog.Clear;
    FLog.Lines.Add('Checksum-repaired copy: ' + ExpandFileName(OutFile));
    if Report.Count = 0 then FLog.Lines.Add('No checksum changes were needed.');
    for I := 0 to Report.Count - 1 do FLog.Lines.Add(Report[I]);
  finally
    Report.Free; OutStream.Free; S.Free;
  end;
end;

procedure TMainForm.NormalizeClick(Sender: TObject);
var
  D: TSaveDialog;
  S, OutStream: TMemoryStream;
  Voice: T4OPVoiceContainer;
  Dumps: TYamaha4OPDumps;
  Report: TStringList;
  OutFile: string;
  I, VCEDCount: Integer;
begin
  if SelectedModel <> ymV50 then
  begin
    FLog.Lines.Add('V50 normalization requires V50 to be selected in the model list.');
    Exit;
  end;
  if not FileExists(FPath.Text) then
  begin
    FLog.Lines.Add('Select a voice file first.');
    Exit;
  end;
  D := TSaveDialog.Create(Self);
  try
    D.Filter := 'Yamaha voice SysEx|*.syx|All files|*.*';
    D.FileName := 'normalized.syx';
    if not D.Execute then Exit;
    OutFile := D.FileName;
  finally
    D.Free;
  end;
  if SameText(ExpandFileName(FPath.Text), ExpandFileName(OutFile)) then
  begin
    FLog.Lines.Add('Input and output paths must be different.');
    Exit;
  end;

  S := TMemoryStream.Create; OutStream := TMemoryStream.Create;
  Voice := T4OPVoiceContainer.Create; Report := TStringList.Create;
  try
    S.LoadFromFile(FPath.Text);
    ScanYamaha4OP(S, Dumps, True);
    VCEDCount := 0;
    for I := 0 to High(Dumps) do
    begin
      if Dumps[I].Status <> ypsValid then
        raise Exception.Create('Input contains an invalid Yamaha dump: ' + Dumps[I].Detail);
      if Dumps[I].Kind = ydkVCED then Inc(VCEDCount);
      if (Dumps[I].Kind = ydkUniversalExtension) and
         not ((Dumps[I].ExtensionID = 'LM  8976AE') or
              (Dumps[I].ExtensionID = 'LM  8023AE') or
              (Dumps[I].ExtensionID = 'LM  8073AE')) then
        raise Exception.Create('Refusing to discard unsupported extension ' + Dumps[I].ExtensionID);
    end;
    if VCEDCount <> 1 then
      raise Exception.CreateFmt('Expected exactly one VCED voice, found %d', [VCEDCount]);
    if not LoadVoiceStrict(S, Voice) then
      raise Exception.Create('Unable to load a complete V50 voice');
    Voice.Model := ymV50;
    if not NormalizeV50Voice(Voice, Report) then
      raise Exception.Create('V50 normalization failed');
    Voice.SysExVoiceToStream(1, OutStream);
    OutStream.SaveToFile(OutFile);
    FLog.Clear;
    FLog.Lines.Add('Normalized V50 copy: ' + ExpandFileName(OutFile));
    FLog.Lines.Add('Changed parameters: ' + IntToStr(Report.Count));
    for I := 0 to Report.Count - 1 do FLog.Lines.Add(Report[I]);
  except
    on E: Exception do
    begin
      FLog.Lines.Add('Normalization refused: ' + E.Message);
    end;
  end;
  Report.Free; Voice.Free; OutStream.Free; S.Free;
end;

end.
