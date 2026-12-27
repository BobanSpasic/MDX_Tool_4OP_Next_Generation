unit frmMain;

{$mode ObjFPC}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ComCtrls,
  ExtCtrls, Grids, TypInfo, untSysExScanner, untYamaha4OPSysEx,
  untYamaha4OPValidation, untYamaha4OPProfiles, unt4OPVoice, unt4OPBank,
  untSafeFileUtils, untYamaha4OPRepair;

type
  TParameterFormat = (pfVMEM, pfVCED);

  TParamDescriptor = class
  public
    Offset: Integer;
    ByteLength: Integer;
    GroupID: Integer;
    BitOffset: Integer;
    BitLength: Integer;
  end;

  TVoiceRecord = record
    Name: string;
    Data: TBytes;
    HexData: TBytes;
    HexBaseOffset: Integer;
    HexSourceOffset: Int64;
    HexIsSysExFrame: Boolean;
    ParamFormat: TParameterFormat;
  end;
  TVoiceRecordArray = array of TVoiceRecord;

  TMainForm = class(TForm)
  private
    FTopPanel: TPanel;
    FMainPanel: TPanel;
    FFilePanel: TPanel;
    FVoicePanel: TPanel;
    FInspectorPanel: TPanel;
    FDirectoryPanel: TPanel;
    FSplitterFileVoice: TSplitter;
    FSplitterVoiceInspector: TSplitter;
    FSplitterHexTree: TSplitter;

    FOpen: TButton;
    FAnalyze: TButton;
    FListBank: TButton;
    FSplitBank: TButton;
    FJoinBank: TButton;
    FRepair: TButton;
    FNormalize: TButton;
    FDirPath: TEdit;
    FFileList: TListBox;
    FVoiceList: TListBox;
    FModel: TComboBox;
    FLog: TMemo;
    FInspectorHeader: TLabel;
    FHexLegend: TLabel;
    FHexGrid: TStringGrid;
    FParamTree: TTreeView;

    FSelectedFile: string;
    FVoiceRecords: TVoiceRecordArray;
    FCurrentParamData: TBytes;
    FCurrentParamFormat: TParameterFormat;
    FHexBytes: TBytes;
    FByteGroups: array of Integer;
    FHexBaseOffset: Integer;
    FHexSourceOffset: Int64;
    FHexIsSysExFrame: Boolean;
    FSelectedParamOffset: Integer;
    FSelectedParamLength: Integer;
    FUpdatingSelection: Boolean;

    procedure OpenClick(Sender: TObject);
    procedure BrowseDirectoryClick(Sender: TObject);
    procedure DirectoryEditingDone(Sender: TObject);
    procedure FileListClick(Sender: TObject);
    procedure VoiceListClick(Sender: TObject);
    procedure RefreshFileList;
    procedure LoadSelectedFile;
    procedure AddVoiceRecord(const AName: string; const AData, AHexData: TBytes;
      AHexBaseOffset: Integer; AHexSourceOffset: Int64;
      AHexIsSysExFrame: Boolean; AParamFormat: TParameterFormat);
    procedure CopyVMEMParams(AVoice: T4OPVoiceContainer; out AData: TBytes);
    procedure CopyVCEDParams(AVoice: T4OPVoiceContainer; out AData: TBytes);
    function ReadBytesAt(AStream: TStream; AOffset: Int64; ACount: Integer): TBytes;
    procedure ClearInspector;
    procedure PopulateHexGrid;
    procedure BuildParameterTree;
    procedure ClearParameterTree;
    procedure AddParameter(AParent: TTreeNode; const AName: string;
      AOffset, ALength, AGroup: Integer; ABitOffset: Integer = -1;
      ABitLength: Integer = 0);
    procedure AddOperatorParameters(AParent: TTreeNode; ABaseOffset,
      AGroup: Integer);
    procedure AddVCEDOperatorParameters(AParent: TTreeNode; ABaseOffset,
      AGroup: Integer);
    procedure HexDrawCell(Sender: TObject; ACol, ARow: Integer;
      ARect: TRect; AState: TGridDrawState);
    procedure HexSelectCell(Sender: TObject; ACol, ARow: Integer;
      var CanSelect: Boolean);
    procedure ParamTreeChange(Sender: TObject; Node: TTreeNode);
    function FindParameterNodeForByte(AByteOffset: Integer): TTreeNode;
    function GroupForVMEMByte(AOffset: Integer): Integer;
    function GroupForVCEDByte(AOffset: Integer): Integer;
    function GroupColor(AGroup: Integer): TColor;

    procedure AnalyzeClick(Sender: TObject);
    procedure ListBankClick(Sender: TObject);
    procedure SplitBankClick(Sender: TObject);
    procedure JoinBankClick(Sender: TObject);
    procedure RepairClick(Sender: TObject);
    procedure NormalizeClick(Sender: TObject);
    function SelectedModel: TYamaha4OPModel;
    function TryLoadBank(AStream: TMemoryStream;
      ABank: T4OPBankContainer): Boolean;
    function LoadVoiceStrict(AStream: TMemoryStream;
      AVoice: T4OPVoiceContainer): Boolean;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

var
  MainForm: TMainForm;

implementation

{$R *.lfm}

const
  HG_HEADER = 0;
  HG_OP4 = 1;
  HG_OP2 = 2;
  HG_OP3 = 3;
  HG_OP1 = 4;
  HG_GLOBAL = 5;
  HG_NAME = 6;
  HG_PEG = 7;
  HG_AMEM = 8;
  HG_EXTENDED = 9;
  HG_RESERVED = 10;
  HG_OTHER = 11;
  HG_CHECKSUM = 12;
  HG_FOOTER = 13;
  MAX_RAW_VMEM_RECORDS = 1024;

constructor TMainForm.Create(AOwner: TComponent);
var
  X: Integer;
begin
  inherited Create(AOwner);
  Caption := 'MDX Tool 4OP - Next Generation';
  Width := 1500;
  Height := 900;
  Constraints.MinWidth := 1000;
  Constraints.MinHeight := 650;
  Position := poScreenCenter;

  FTopPanel := TPanel.Create(Self);
  FTopPanel.Parent := Self;
  FTopPanel.Align := alTop;
  FTopPanel.Height := 44;
  FTopPanel.BevelOuter := bvNone;

  FAnalyze := TButton.Create(Self);
  FAnalyze.Parent := FTopPanel;
  FAnalyze.SetBounds(8, 7, 88, 30);
  FAnalyze.Caption := 'Analyze';
  FAnalyze.OnClick := @AnalyzeClick;

  FListBank := TButton.Create(Self);
  FListBank.Parent := FTopPanel;
  FListBank.SetBounds(102, 7, 88, 30);
  FListBank.Caption := 'Reload';
  FListBank.OnClick := @ListBankClick;

  FSplitBank := TButton.Create(Self);
  FSplitBank.Parent := FTopPanel;
  FSplitBank.SetBounds(196, 7, 112, 30);
  FSplitBank.Caption := 'Split bank...';
  FSplitBank.OnClick := @SplitBankClick;

  FJoinBank := TButton.Create(Self);
  FJoinBank.Parent := FTopPanel;
  FJoinBank.SetBounds(314, 7, 112, 30);
  FJoinBank.Caption := 'Join voices...';
  FJoinBank.OnClick := @JoinBankClick;

  FRepair := TButton.Create(Self);
  FRepair.Parent := FTopPanel;
  FRepair.SetBounds(432, 7, 145, 30);
  FRepair.Caption := 'Repair checksums...';
  FRepair.OnClick := @RepairClick;

  FNormalize := TButton.Create(Self);
  FNormalize.Parent := FTopPanel;
  FNormalize.SetBounds(583, 7, 140, 30);
  FNormalize.Caption := 'Normalize V50...';
  FNormalize.OnClick := @NormalizeClick;

  FModel := TComboBox.Create(Self);
  FModel.Parent := FTopPanel;
  FModel.SetBounds(Width - 190, 7, 178, 30);
  FModel.Anchors := [akTop, akRight];
  FModel.Style := csDropDownList;
  FModel.Items.Add('DX21');
  FModel.Items.Add('TX81Z');
  FModel.Items.Add('DX11');
  FModel.Items.Add('V50');
  FModel.ItemIndex := 3;

  FMainPanel := TPanel.Create(Self);
  FMainPanel.Parent := Self;
  FMainPanel.Align := alClient;
  FMainPanel.BevelOuter := bvNone;

  FFilePanel := TPanel.Create(Self);
  FFilePanel.Parent := FMainPanel;
  FFilePanel.Align := alLeft;
  FFilePanel.Width := 280;
  FFilePanel.BevelOuter := bvNone;

  FSplitterFileVoice := TSplitter.Create(Self);
  FSplitterFileVoice.Parent := FMainPanel;
  FSplitterFileVoice.Align := alLeft;
  FSplitterFileVoice.Width := 8;

  FVoicePanel := TPanel.Create(Self);
  FVoicePanel.Parent := FMainPanel;
  FVoicePanel.Align := alLeft;
  FVoicePanel.Width := 384;
  FVoicePanel.BevelOuter := bvNone;

  FSplitterVoiceInspector := TSplitter.Create(Self);
  FSplitterVoiceInspector.Parent := FMainPanel;
  FSplitterVoiceInspector.Align := alLeft;
  FSplitterVoiceInspector.Width := 8;

  FInspectorPanel := TPanel.Create(Self);
  FInspectorPanel.Parent := FMainPanel;
  FInspectorPanel.Align := alClient;
  FInspectorPanel.BevelOuter := bvNone;

  FDirectoryPanel := TPanel.Create(Self);
  FDirectoryPanel.Parent := FFilePanel;
  FDirectoryPanel.Align := alTop;
  FDirectoryPanel.Height := 36;
  FDirectoryPanel.BevelOuter := bvNone;

  FOpen := TButton.Create(Self);
  FOpen.Parent := FDirectoryPanel;
  FOpen.Align := alRight;
  FOpen.Width := 76;
  FOpen.Caption := 'Browse...';
  FOpen.OnClick := @OpenClick;

  FDirPath := TEdit.Create(Self);
  FDirPath.Parent := FDirectoryPanel;
  FDirPath.Align := alClient;
  FDirPath.Text := GetCurrentDir;
  FDirPath.OnEditingDone := @DirectoryEditingDone;

  FFileList := TListBox.Create(Self);
  FFileList.Parent := FFilePanel;
  FFileList.Align := alClient;
  FFileList.Sorted := True;
  FFileList.OnClick := @FileListClick;

  FVoiceList := TListBox.Create(Self);
  FVoiceList.Parent := FVoicePanel;
  FVoiceList.Align := alClient;
  FVoiceList.OnClick := @VoiceListClick;

  FLog := TMemo.Create(Self);
  FLog.Parent := FVoicePanel;
  FLog.Align := alBottom;
  FLog.Height := 180;
  FLog.ReadOnly := True;
  FLog.ScrollBars := ssAutoBoth;
  FLog.WordWrap := False;
  FLog.Lines.Add('Diagnostics will appear here.');

  FInspectorHeader := TLabel.Create(Self);
  FInspectorHeader.Parent := FInspectorPanel;
  FInspectorHeader.Align := alTop;
  FInspectorHeader.Height := 26;
  FInspectorHeader.Layout := tlCenter;
  FInspectorHeader.Caption := 'Hex inspector — select a file and voice';

  FHexLegend := TLabel.Create(Self);
  FHexLegend.Parent := FInspectorPanel;
  FHexLegend.Align := alTop;
  FHexLegend.Height := 22;
  FHexLegend.Font.Size := 8;
  FHexLegend.Caption := 'Legend: Header / OP4 / OP2 / OP3 / OP1 / Global / Name / Pitch EG / AMEM / Extended / Reserved / Checksum / Footer';

  FParamTree := TTreeView.Create(Self);
  FParamTree.Parent := FInspectorPanel;
  FParamTree.Align := alBottom;
  FParamTree.Height := 235;
  FParamTree.ReadOnly := True;
  FParamTree.OnChange := @ParamTreeChange;

  FSplitterHexTree := TSplitter.Create(Self);
  FSplitterHexTree.Parent := FInspectorPanel;
  FSplitterHexTree.Align := alBottom;
  FSplitterHexTree.Height := 8;

  FHexGrid := TStringGrid.Create(Self);
  FHexGrid.Parent := FInspectorPanel;
  FHexGrid.Align := alClient;
  FHexGrid.ColCount := 18;
  FHexGrid.RowCount := 2;
  FHexGrid.FixedCols := 1;
  FHexGrid.FixedRows := 1;
  FHexGrid.DefaultRowHeight := 22;
  FHexGrid.DefaultColWidth := 34;
  FHexGrid.ColWidths[0] := 90;
  for X := 1 to 16 do FHexGrid.ColWidths[X] := 34;
  FHexGrid.ColWidths[17] := 130;
  FHexGrid.Options := [goFixedVertLine, goFixedHorzLine, goVertLine,
    goHorzLine, goColSizing];
  FHexGrid.DefaultDrawing := False;
  FHexGrid.OnDrawCell := @HexDrawCell;
  FHexGrid.OnSelectCell := @HexSelectCell;
  FHexGrid.Cells[0, 0] := 'Source offset';
  for X := 0 to 15 do FHexGrid.Cells[X + 1, 0] := IntToHex(X, 2);
  FHexGrid.Cells[17, 0] := 'ASCII';

  FSelectedParamOffset := -1;
  FSelectedParamLength := 0;
  FHexBaseOffset := -1;
  FUpdatingSelection := False;
  RefreshFileList;
end;

destructor TMainForm.Destroy;
begin
  if Assigned(FParamTree) then ClearParameterTree;
  inherited Destroy;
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

function TMainForm.ReadBytesAt(AStream: TStream; AOffset: Int64;
  ACount: Integer): TBytes;
begin
  Result := nil;
  if (ACount <= 0) or (AOffset < 0) or (AOffset + ACount > AStream.Size) then Exit;
  SetLength(Result, ACount);
  AStream.Position := AOffset;
  AStream.ReadBuffer(Result[0], ACount);
end;

procedure TMainForm.CopyVMEMParams(AVoice: T4OPVoiceContainer; out AData: TBytes);
var
  P: T4OP_V50_VMEM_Params;
begin
  P := AVoice.Get_VMEM_Params;
  SetLength(AData, 128);
  Move(P.VMEM.params[0], AData[0], 73);
  Move(P.AMEM.params[0], AData[73], 11);
  Move(P.AMEM3.params[0], AData[84], 44);
end;

procedure TMainForm.CopyVCEDParams(AVoice: T4OPVoiceContainer; out AData: TBytes);
var
  P: T4OP_V50_VCED_Params;
begin
  P := AVoice.Get_VCED_Params;
  SetLength(AData, 93);
  Move(P.VCED.params[0], AData[0], 93);
end;

procedure TMainForm.RefreshFileList;
var
  SR: TSearchRec;
  SearchPath: string;
begin
  FFileList.Items.BeginUpdate;
  try
    FFileList.Items.Clear;
    FSelectedFile := '';
    if DirectoryExists(FDirPath.Text) then
    begin
      SearchPath := IncludeTrailingPathDelimiter(FDirPath.Text) + '*';
      if FindFirst(SearchPath, faAnyFile, SR) = 0 then
      begin
        repeat
          if ((SR.Attr and faDirectory) = 0) and
             (SR.Name <> '.') and (SR.Name <> '..') then
            FFileList.Items.Add(SR.Name);
        until FindNext(SR) <> 0;
        FindClose(SR);
      end;
    end;
  finally
    FFileList.Items.EndUpdate;
  end;
  FVoiceList.Clear;
  FLog.Clear;
  ClearInspector;
end;

procedure TMainForm.OpenClick(Sender: TObject);
begin
  BrowseDirectoryClick(Sender);
end;

procedure TMainForm.BrowseDirectoryClick(Sender: TObject);
var
  DirName: string;
begin
  DirName := FDirPath.Text;
  if SelectDirectory('Select folder', '', DirName) then
  begin
    FDirPath.Text := DirName;
    RefreshFileList;
  end;
end;

procedure TMainForm.DirectoryEditingDone(Sender: TObject);
begin
  RefreshFileList;
end;

procedure TMainForm.FileListClick(Sender: TObject);
begin
  if FFileList.ItemIndex < 0 then Exit;
  FSelectedFile := IncludeTrailingPathDelimiter(FDirPath.Text) +
    FFileList.Items[FFileList.ItemIndex];
  LoadSelectedFile;
end;

procedure TMainForm.AddVoiceRecord(const AName: string; const AData,
  AHexData: TBytes; AHexBaseOffset: Integer; AHexSourceOffset: Int64;
  AHexIsSysExFrame: Boolean; AParamFormat: TParameterFormat);
var
  N: Integer;
  VoiceName: string;
begin
  N := Length(FVoiceRecords);
  SetLength(FVoiceRecords, N + 1);
  VoiceName := Trim(AName);
  if VoiceName = '' then VoiceName := Format('Voice %.2d', [N + 1]);
  FVoiceRecords[N].Name := VoiceName;
  FVoiceRecords[N].Data := Copy(AData, 0, Length(AData));
  FVoiceRecords[N].HexData := Copy(AHexData, 0, Length(AHexData));
  FVoiceRecords[N].HexBaseOffset := AHexBaseOffset;
  FVoiceRecords[N].HexSourceOffset := AHexSourceOffset;
  FVoiceRecords[N].HexIsSysExFrame := AHexIsSysExFrame;
  FVoiceRecords[N].ParamFormat := AParamFormat;
  FVoiceList.Items.Add(Format('%.2d  %s', [N + 1, VoiceName]));
end;

procedure TMainForm.LoadSelectedFile;
var
  S, VoiceStream: TMemoryStream;
  Bank: T4OPBankContainer;
  Voice: T4OPVoiceContainer;
  Dumps: TYamaha4OPDumps;
  Frames: TSysExFrames;
  D: TYamaha4OPDump;
  FrameBytes, HexBytes, Data: TBytes;
  I, BankDumpIndex, VoiceCount, Count, TotalCount, InvalidFrames,
    InvalidDumps, UnsupportedDumps: Integer;
  BundleStart: Integer;
  NameText, Ext: string;
  IsBankFrame: Boolean;
begin
  FLog.Clear;
  FVoiceList.Clear;
  SetLength(FVoiceRecords, 0);
  ClearInspector;
  if (FSelectedFile = '') or not FileExists(FSelectedFile) then
  begin
    FLog.Lines.Add('Select an existing file from the file list.');
    Exit;
  end;

  S := TMemoryStream.Create;
  VoiceStream := TMemoryStream.Create;
  Bank := T4OPBankContainer.Create;
  Voice := T4OPVoiceContainer.Create;
  try
    S.LoadFromFile(FSelectedFile);
    Ext := LowerCase(ExtractFileExt(FSelectedFile));
    FLog.Lines.Add('File: ' + ExpandFileName(FSelectedFile));
    FLog.Lines.Add('Size: ' + IntToStr(S.Size) + ' bytes');
    FLog.Lines.Add('Selected conversion/profile model: ' + FModel.Text);

    if Ext = '.mid' then
    begin
      FLog.Lines.Add('Standard MIDI File detected.');
      FLog.Lines.Add('MIDI SysEx extraction is supported by the native converter CLI but is not yet connected to this GUI inspector.');
      if S.Size > 4096 then Count := 4096 else Count := Integer(S.Size);
      FHexBytes := ReadBytesAt(S, 0, Count);
      FHexBaseOffset := -1;
      FHexSourceOffset := 0;
      FHexIsSysExFrame := False;
      FInspectorHeader.Caption := 'Raw Standard MIDI file preview — no decoded voice mapping';
      PopulateHexGrid;
      Exit;
    end;

    ScanSysEx(S, Frames, True);
    FLog.Lines.Add('SysEx frames: ' + IntToStr(Length(Frames)));
    InvalidFrames := 0;
    for I := 0 to High(Frames) do
      if (not Frames[I].Terminated) or (not Frames[I].SevenBitData) then
      begin
        Inc(InvalidFrames);
        FLog.Lines.Add(Format('  Frame %d warning: terminated=%s seven-bit=%s',
          [I + 1, BoolToStr(Frames[I].Terminated, True),
           BoolToStr(Frames[I].SevenBitData, True)]));
      end;
    if Length(Frames) > 0 then
      if InvalidFrames = 0 then FLog.Lines.Add('SysEx framing: valid.')
      else FLog.Lines.Add(Format('SysEx framing: %d frame(s) incomplete or non-7-bit.', [InvalidFrames]));

    ScanYamaha4OP(S, Dumps, True);
    FLog.Lines.Add('Yamaha 4-OP structures: ' + IntToStr(Length(Dumps)));
    InvalidDumps := 0;
    UnsupportedDumps := 0;
    for I := 0 to High(Dumps) do
    begin
      case Dumps[I].Status of
        ypsMalformed, ypsChecksumMismatch, ypsInvalid7BitData: Inc(InvalidDumps);
        ypsUnsupported, ypsNotYamaha: Inc(UnsupportedDumps);
      end;
      FLog.Lines.Add(Format('  offset=%d length=%d kind=%s status=%s extension="%s": %s',
        [Dumps[I].Offset, Dumps[I].FrameLength,
         GetEnumName(TypeInfo(TYamaha4OPDumpKind), Ord(Dumps[I].Kind)),
         GetEnumName(TypeInfo(TYamaha4OPParseStatus), Ord(Dumps[I].Status)),
         Dumps[I].ExtensionID, Dumps[I].Detail]));
    end;
    if Length(Dumps) > 0 then
    begin
      if InvalidDumps > 0 then
        FLog.Lines.Add(Format('Yamaha integrity: %d malformed/checksum-invalid structure(s).', [InvalidDumps]))
      else if UnsupportedDumps > 0 then
        FLog.Lines.Add(Format('Yamaha integrity: no recognized damage; %d structure(s) are unsupported or non-Yamaha.', [UnsupportedDumps]))
      else
        FLog.Lines.Add('Yamaha integrity: all recognized structures valid.');
    end;

    if TryLoadBank(S, Bank) then
    begin
      BankDumpIndex := -1;
      for I := 0 to High(Dumps) do
        if (Dumps[I].Kind = ydkVMEM) and (Dumps[I].Status = ypsValid) then
        begin
          BankDumpIndex := I;
          Break;
        end;
      IsBankFrame := BankDumpIndex >= 0;
      if IsBankFrame then
      begin
        D := Dumps[BankDumpIndex];
        FrameBytes := ReadBytesAt(S, D.Offset, Integer(D.FrameLength));
        FLog.Lines.Add('Detected Yamaha 4-OP VMEM SysEx bank.');
      FLog.Lines.Add('Source model: generic VMEM bytes do not identify the instrument reliably.');
      end
      else
      begin
        FrameBytes := ReadBytesAt(S, 0, Integer(S.Size));
        FLog.Lines.Add('Detected raw Yamaha 4-OP VMEM bank.');
        FLog.Lines.Add('Source model: generic VMEM bytes do not identify the instrument reliably.');
        FLog.Lines.Add('Integrity: 32 complete 128-byte VMEM records.');
      end;

      for I := 1 to 32 do
      begin
        if not Bank.GetVoice(I, Voice) then Continue;
        Voice.Model := SelectedModel;
        CopyVMEMParams(Voice, Data);
        NameText := Voice.GetVoiceName;
        if IsBankFrame then
          AddVoiceRecord(NameText, Data, FrameBytes, 6 + (I - 1) * 128,
            D.Offset, True, pfVMEM)
        else
          AddVoiceRecord(NameText, Data, FrameBytes, (I - 1) * 128,
            0, False, pfVMEM);
      end;
      FLog.Lines.Add('Voice records loaded: ' + IntToStr(Length(FVoiceRecords)));
    end
    else if ((Ext = '.vmm') or (Ext = '.bin')) and
            (S.Size >= 128) and ((S.Size mod 128) = 0) then
    begin
      TotalCount := S.Size div 128;
      Count := TotalCount;
      if Count > MAX_RAW_VMEM_RECORDS then
      begin
        Count := MAX_RAW_VMEM_RECORDS;
        FLog.Lines.Add(Format('Large raw VMEM file: showing the first %d of %d records.',
          [Count, TotalCount]));
      end;
      for I := 0 to Count - 1 do
      begin
        Data := ReadBytesAt(S, Int64(I) * 128, 128);
        VoiceStream.Clear;
        VoiceStream.WriteBuffer(Data[0], 128);
        VoiceStream.Position := 0;
        if Voice.Load_VMEM_FromStream(VoiceStream, 0) then
          NameText := Voice.GetVoiceName
        else
          NameText := '';
        AddVoiceRecord(NameText, Data, Data, 0, Int64(I) * 128, False, pfVMEM);
      end;
      FLog.Lines.Add(Format('Detected raw VMEM records: %d (displaying %d)',
        [TotalCount, Count]));
      FLog.Lines.Add('Source model: generic VMEM bytes do not identify the instrument reliably.');
      FLog.Lines.Add('Integrity: file length matches complete 128-byte record boundaries.');
    end
    else
    begin
      BundleStart := 0;
      VoiceCount := 0;
      for I := 0 to High(Dumps) do
      begin
        if (Dumps[I].Kind <> ydkVCED) or (Dumps[I].Status <> ypsValid) then Continue;
        if Voice.Load_Voice_FromStream(S, BundleStart) then
        begin
          Voice.Model := SelectedModel;
          CopyVCEDParams(Voice, Data);
          NameText := Voice.GetVoiceName;
          HexBytes := ReadBytesAt(S, Dumps[I].Offset, Integer(Dumps[I].FrameLength));
          AddVoiceRecord(NameText, Data, HexBytes, 6, Dumps[I].Offset,
            True, pfVCED);
          FLog.Lines.Add(Format('  VCED source frame at offset %d; associated extension frames are decoded by the voice container.', [Dumps[I].Offset]));
          Inc(VoiceCount);
        end;
        BundleStart := Integer(Dumps[I].Offset + Dumps[I].FrameLength);
      end;
      if VoiceCount > 0 then
      begin
        FLog.Lines.Add(Format('Decoded VCED voice records: %d', [VoiceCount]));
        FLog.Lines.Add('Source model: not reliably identifiable from VCED alone.');
      end;
    end;

    if Length(FVoiceRecords) = 0 then
    begin
      if ((Ext = '.vmm') or (Ext = '.bin')) and ((S.Size mod 128) <> 0) then
        FLog.Lines.Add('Raw VMEM length is not a multiple of 128 bytes; the file may be truncated or damaged.');
      FLog.Lines.Add('No supported Yamaha 4-OP voice records were detected.');
      FLog.Lines.Add('The file may be a valid but currently unsupported format.');
      if S.Size > 4096 then Count := 4096 else Count := Integer(S.Size);
      FHexBytes := ReadBytesAt(S, 0, Count);
      FHexBaseOffset := -1;
      FHexSourceOffset := 0;
      FHexIsSysExFrame := False;
      FInspectorHeader.Caption := 'Raw file preview — no verified parameter mapping';
      PopulateHexGrid;
    end
    else
    begin
      FVoiceList.ItemIndex := 0;
      VoiceListClick(FVoiceList);
    end;
  finally
    Voice.Free;
    Bank.Free;
    VoiceStream.Free;
    S.Free;
  end;
end;

procedure TMainForm.VoiceListClick(Sender: TObject);
var
  Index: Integer;
  R: TVoiceRecord;
begin
  Index := FVoiceList.ItemIndex;
  if (Index < 0) or (Index >= Length(FVoiceRecords)) then Exit;
  R := FVoiceRecords[Index];
  FCurrentParamData := Copy(R.Data, 0, Length(R.Data));
  FCurrentParamFormat := R.ParamFormat;
  FHexBytes := Copy(R.HexData, 0, Length(R.HexData));
  FHexBaseOffset := R.HexBaseOffset;
  FHexSourceOffset := R.HexSourceOffset;
  FHexIsSysExFrame := R.HexIsSysExFrame;
  FSelectedParamOffset := -1;
  FSelectedParamLength := 0;

  if R.ParamFormat = pfVCED then
    FInspectorHeader.Caption := Format('%s — VCED SysEx frame at source offset $%.8x',
      [R.Name, R.HexSourceOffset])
  else if R.HexIsSysExFrame then
    FInspectorHeader.Caption := Format('%s — VMEM bank frame at source offset $%.8x; voice %d',
      [R.Name, R.HexSourceOffset, Index + 1])
  else
    FInspectorHeader.Caption := Format('%s — VMEM record at source offset $%.8x',
      [R.Name, R.HexSourceOffset]);

  BuildParameterTree;
  PopulateHexGrid;
end;

procedure TMainForm.ClearInspector;
begin
  SetLength(FCurrentParamData, 0);
  FCurrentParamFormat := pfVMEM;
  SetLength(FHexBytes, 0);
  SetLength(FByteGroups, 0);
  FHexBaseOffset := -1;
  FHexSourceOffset := 0;
  FHexIsSysExFrame := False;
  FSelectedParamOffset := -1;
  FSelectedParamLength := 0;
  ClearParameterTree;
  FInspectorHeader.Caption := 'Hex inspector — select a file and voice';
  PopulateHexGrid;
end;

function TMainForm.GroupForVMEMByte(AOffset: Integer): Integer;
begin
  if (AOffset >= 0) and (AOffset < 10) then Result := HG_OP4
  else if AOffset < 20 then Result := HG_OP2
  else if AOffset < 30 then Result := HG_OP3
  else if AOffset < 40 then Result := HG_OP1
  else if AOffset < 57 then Result := HG_GLOBAL
  else if AOffset < 67 then Result := HG_NAME
  else if AOffset < 73 then Result := HG_PEG
  else if AOffset < 84 then Result := HG_AMEM
  else if AOffset < 101 then Result := HG_EXTENDED
  else if AOffset < 128 then Result := HG_RESERVED
  else Result := HG_OTHER;
end;

function TMainForm.GroupForVCEDByte(AOffset: Integer): Integer;
begin
  if (AOffset >= 0) and (AOffset < 13) then Result := HG_OP4
  else if AOffset < 26 then Result := HG_OP2
  else if AOffset < 39 then Result := HG_OP3
  else if AOffset < 52 then Result := HG_OP1
  else if AOffset < 77 then Result := HG_GLOBAL
  else if AOffset < 87 then Result := HG_NAME
  else if AOffset < 93 then Result := HG_PEG
  else Result := HG_OTHER;
end;

function TMainForm.GroupColor(AGroup: Integer): TColor;
begin
  case AGroup of
    HG_HEADER: Result := RGBToColor(224, 224, 224);
    HG_OP4: Result := RGBToColor(255, 235, 205);
    HG_OP2: Result := RGBToColor(221, 235, 247);
    HG_OP3: Result := RGBToColor(226, 239, 218);
    HG_OP1: Result := RGBToColor(242, 220, 219);
    HG_GLOBAL: Result := RGBToColor(255, 242, 204);
    HG_NAME: Result := RGBToColor(217, 210, 233);
    HG_PEG: Result := RGBToColor(208, 224, 227);
    HG_AMEM: Result := RGBToColor(234, 209, 220);
    HG_EXTENDED: Result := RGBToColor(218, 238, 243);
    HG_RESERVED: Result := RGBToColor(242, 242, 242);
    HG_CHECKSUM: Result := RGBToColor(255, 220, 180);
    HG_FOOTER: Result := RGBToColor(210, 210, 210);
  else
    Result := clWindow;
  end;
end;

procedure TMainForm.PopulateHexGrid;
var
  I, RowIndex, ColIndex, ByteIndex, RowCount: Integer;
  AsciiText: string;
  B: Byte;
begin
  if Length(FHexBytes) = 0 then
  begin
    FHexGrid.RowCount := 2;
    for ColIndex := 0 to 17 do
      for RowIndex := 1 to 1 do FHexGrid.Cells[ColIndex, RowIndex] := '';
    FHexGrid.Invalidate;
    Exit;
  end;

  SetLength(FByteGroups, Length(FHexBytes));
  for I := 0 to High(FHexBytes) do
  begin
    FByteGroups[I] := HG_OTHER;
    if FHexIsSysExFrame then
    begin
      if I < 6 then FByteGroups[I] := HG_HEADER
      else if I = Length(FHexBytes) - 2 then FByteGroups[I] := HG_CHECKSUM
      else if I = Length(FHexBytes) - 1 then FByteGroups[I] := HG_FOOTER
      else if (FHexBaseOffset >= 0) and
              (I >= FHexBaseOffset) and
              (I < FHexBaseOffset + Length(FCurrentParamData)) then
      begin
        if FCurrentParamFormat = pfVMEM then
          FByteGroups[I] := GroupForVMEMByte(I - FHexBaseOffset)
        else
          FByteGroups[I] := GroupForVCEDByte(I - FHexBaseOffset);
      end;
    end
    else if (FHexBaseOffset >= 0) and
            (I >= FHexBaseOffset) and
            (I < FHexBaseOffset + Length(FCurrentParamData)) then
    begin
      if FCurrentParamFormat = pfVMEM then
        FByteGroups[I] := GroupForVMEMByte(I - FHexBaseOffset)
      else
        FByteGroups[I] := GroupForVCEDByte(I - FHexBaseOffset);
    end;
  end;

  RowCount := (Length(FHexBytes) + 15) div 16;
  FHexGrid.RowCount := RowCount + 1;
  for ColIndex := 0 to 17 do FHexGrid.Cells[ColIndex, 0] := '';
  FHexGrid.Cells[0, 0] := 'Source offset';
  for ColIndex := 0 to 15 do FHexGrid.Cells[ColIndex + 1, 0] := IntToHex(ColIndex, 2);
  FHexGrid.Cells[17, 0] := 'ASCII';

  for RowIndex := 0 to RowCount - 1 do
  begin
    if FHexSourceOffset >= 0 then
      FHexGrid.Cells[0, RowIndex + 1] :=
        IntToHex(FHexSourceOffset + (RowIndex * 16), 8)
    else
      FHexGrid.Cells[0, RowIndex + 1] := IntToHex(RowIndex * 16, 8);
    AsciiText := '';
    for ColIndex := 0 to 15 do
    begin
      ByteIndex := RowIndex * 16 + ColIndex;
      if ByteIndex < Length(FHexBytes) then
      begin
        B := FHexBytes[ByteIndex];
        FHexGrid.Cells[ColIndex + 1, RowIndex + 1] := IntToHex(B, 2);
        if (B >= 32) and (B <= 126) then AsciiText := AsciiText + Chr(B)
        else AsciiText := AsciiText + '.';
      end
      else
        FHexGrid.Cells[ColIndex + 1, RowIndex + 1] := '';
    end;
    FHexGrid.Cells[17, RowIndex + 1] := AsciiText;
  end;
  FHexGrid.TopRow := 1;
  FHexGrid.Invalidate;
end;

procedure TMainForm.ClearParameterTree;
var
  I: Integer;
begin
  FUpdatingSelection := True;
  try
    for I := 0 to FParamTree.Items.Count - 1 do
      if FParamTree.Items[I].Data <> nil then
        TParamDescriptor(FParamTree.Items[I].Data).Free;
    FParamTree.Items.Clear;
  finally
    FUpdatingSelection := False;
  end;
end;

procedure TMainForm.AddParameter(AParent: TTreeNode; const AName: string;
  AOffset, ALength, AGroup: Integer; ABitOffset: Integer;
  ABitLength: Integer);
var
  Node: TTreeNode;
  Desc: TParamDescriptor;
  V, Mask: Integer;
  DisplayText: string;
begin
  DisplayText := AName;
  if (AOffset >= 0) and (AOffset < Length(FCurrentParamData)) then
  begin
    V := FCurrentParamData[AOffset];
    if ABitLength > 0 then
    begin
      Mask := (1 shl ABitLength) - 1;
      V := (V shr ABitOffset) and Mask;
      DisplayText := Format('%s  [bits %d..%d = %d]',
        [AName, ABitOffset, ABitOffset + ABitLength - 1, V]);
    end
    else if ALength = 1 then
      DisplayText := Format('%s  [$%.2x]', [AName, V]);
  end;

  Node := FParamTree.Items.AddChild(AParent, DisplayText);
  Desc := TParamDescriptor.Create;
  Desc.Offset := AOffset;
  Desc.ByteLength := ALength;
  Desc.GroupID := AGroup;
  Desc.BitOffset := ABitOffset;
  Desc.BitLength := ABitLength;
  Node.Data := Desc;
end;

procedure TMainForm.AddOperatorParameters(AParent: TTreeNode;
  ABaseOffset, AGroup: Integer);
var
  PackedNode: TTreeNode;
begin
  AddParameter(AParent, 'Attack rate', ABaseOffset + 0, 1, AGroup);
  AddParameter(AParent, 'Decay 1 rate', ABaseOffset + 1, 1, AGroup);
  AddParameter(AParent, 'Decay 2 rate', ABaseOffset + 2, 1, AGroup);
  AddParameter(AParent, 'Release rate', ABaseOffset + 3, 1, AGroup);
  AddParameter(AParent, 'Decay 1 level', ABaseOffset + 4, 1, AGroup);
  AddParameter(AParent, 'Level scaling', ABaseOffset + 5, 1, AGroup);
  PackedNode := FParamTree.Items.AddChild(AParent, 'AME / EBS / KVS');
  AddParameter(PackedNode, 'Packed byte', ABaseOffset + 6, 1, AGroup);
  AddParameter(PackedNode, 'AME', ABaseOffset + 6, 1, AGroup, 6, 1);
  AddParameter(PackedNode, 'EBS', ABaseOffset + 6, 1, AGroup, 3, 1);
  AddParameter(PackedNode, 'Key velocity sensitivity', ABaseOffset + 6, 1, AGroup, 0, 3);
  AddParameter(AParent, 'Output level', ABaseOffset + 7, 1, AGroup);
  AddParameter(AParent, 'Frequency', ABaseOffset + 8, 1, AGroup);
  PackedNode := FParamTree.Items.AddChild(AParent, 'LS2 / KVS2 / RS / DET');
  AddParameter(PackedNode, 'Packed byte', ABaseOffset + 9, 1, AGroup);
  AddParameter(PackedNode, 'LS2', ABaseOffset + 9, 1, AGroup, 6, 1);
  AddParameter(PackedNode, 'KVS2', ABaseOffset + 9, 1, AGroup, 5, 1);
  AddParameter(PackedNode, 'Rate scaling', ABaseOffset + 9, 1, AGroup, 3, 2);
  AddParameter(PackedNode, 'Detune', ABaseOffset + 9, 1, AGroup, 0, 3);
end;

procedure TMainForm.AddVCEDOperatorParameters(AParent: TTreeNode;
  ABaseOffset, AGroup: Integer);
begin
  AddParameter(AParent, 'Attack rate', ABaseOffset + 0, 1, AGroup);
  AddParameter(AParent, 'Decay 1 rate', ABaseOffset + 1, 1, AGroup);
  AddParameter(AParent, 'Decay 2 rate', ABaseOffset + 2, 1, AGroup);
  AddParameter(AParent, 'Release rate', ABaseOffset + 3, 1, AGroup);
  AddParameter(AParent, 'Decay 1 level', ABaseOffset + 4, 1, AGroup);
  AddParameter(AParent, 'Level scaling', ABaseOffset + 5, 1, AGroup);
  AddParameter(AParent, 'Rate scaling', ABaseOffset + 6, 1, AGroup);
  AddParameter(AParent, 'EG bias sensitivity', ABaseOffset + 7, 1, AGroup);
  AddParameter(AParent, 'AM enable', ABaseOffset + 8, 1, AGroup);
  AddParameter(AParent, 'Key velocity sensitivity', ABaseOffset + 9, 1, AGroup);
  AddParameter(AParent, 'Output level', ABaseOffset + 10, 1, AGroup);
  AddParameter(AParent, 'Frequency', ABaseOffset + 11, 1, AGroup);
  AddParameter(AParent, 'Detune', ABaseOffset + 12, 1, AGroup);
end;

procedure TMainForm.BuildParameterTree;
var
  Root, GroupNode, PackedNode: TTreeNode;
  I: Integer;
begin
  ClearParameterTree;
  if FCurrentParamFormat = pfVCED then
  begin
    if Length(FCurrentParamData) <> 93 then
    begin
      FParamTree.Items.Add(nil, 'No verified Yamaha 4OP VCED parameter mapping');
      Exit;
    end;
    Root := FParamTree.Items.Add(nil, 'Yamaha 4OP VCED — 93 source bytes');
    GroupNode := FParamTree.Items.AddChild(Root, 'OP4  [00-0C]');
    AddVCEDOperatorParameters(GroupNode, 0, HG_OP4);
    GroupNode := FParamTree.Items.AddChild(Root, 'OP2  [0D-19]');
    AddVCEDOperatorParameters(GroupNode, 13, HG_OP2);
    GroupNode := FParamTree.Items.AddChild(Root, 'OP3  [1A-26]');
    AddVCEDOperatorParameters(GroupNode, 26, HG_OP3);
    GroupNode := FParamTree.Items.AddChild(Root, 'OP1  [27-33]');
    AddVCEDOperatorParameters(GroupNode, 39, HG_OP1);

    GroupNode := FParamTree.Items.AddChild(Root, 'Global parameters  [34-4C]');
    AddParameter(GroupNode, 'Algorithm', 52, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'Feedback', 53, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'LFO speed', 54, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'LFO delay', 55, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'Pitch modulation depth', 56, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'Amplitude modulation depth', 57, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'LFO sync', 58, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'LFO waveform', 59, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'Pitch modulation sensitivity', 60, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'Amplitude modulation sensitivity', 61, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'Transpose', 62, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'Poly / mono', 63, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'Pitch bend range', 64, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'Portamento mode', 65, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'Portamento time', 66, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'Foot controller volume', 67, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'Sustain', 68, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'Portamento enable', 69, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'Chorus', 70, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'Mod wheel pitch', 71, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'Mod wheel amplitude', 72, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'Breath controller pitch', 73, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'Breath controller amplitude', 74, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'Breath controller pitch bias', 75, 1, HG_GLOBAL);
    AddParameter(GroupNode, 'Breath controller EG bias', 76, 1, HG_GLOBAL);

    GroupNode := FParamTree.Items.AddChild(Root, 'Voice name  [4D-56]');
    for I := 0 to 9 do
      AddParameter(GroupNode, Format('Name character %d', [I + 1]),
        77 + I, 1, HG_NAME);
    GroupNode := FParamTree.Items.AddChild(Root, 'Pitch EG  [57-5C]');
    AddParameter(GroupNode, 'Pitch EG rate 1', 87, 1, HG_PEG);
    AddParameter(GroupNode, 'Pitch EG rate 2', 88, 1, HG_PEG);
    AddParameter(GroupNode, 'Pitch EG rate 3', 89, 1, HG_PEG);
    AddParameter(GroupNode, 'Pitch EG level 1', 90, 1, HG_PEG);
    AddParameter(GroupNode, 'Pitch EG level 2', 91, 1, HG_PEG);
    AddParameter(GroupNode, 'Pitch EG level 3', 92, 1, HG_PEG);
    FParamTree.FullExpand;
    Exit;
  end;

  if Length(FCurrentParamData) <> 128 then
  begin
    FParamTree.Items.Add(nil, 'No verified Yamaha 4OP VMEM parameter mapping');
    Exit;
  end;

  Root := FParamTree.Items.Add(nil, 'Yamaha 4OP VMEM — 128 bytes');
  GroupNode := FParamTree.Items.AddChild(Root, 'OP4  [00-09]');
  AddOperatorParameters(GroupNode, 0, HG_OP4);
  GroupNode := FParamTree.Items.AddChild(Root, 'OP2  [0A-13]');
  AddOperatorParameters(GroupNode, 10, HG_OP2);
  GroupNode := FParamTree.Items.AddChild(Root, 'OP3  [14-1D]');
  AddOperatorParameters(GroupNode, 20, HG_OP3);
  GroupNode := FParamTree.Items.AddChild(Root, 'OP1  [1E-27]');
  AddOperatorParameters(GroupNode, 30, HG_OP1);

  GroupNode := FParamTree.Items.AddChild(Root, 'Global parameters  [28-38]');
  PackedNode := FParamTree.Items.AddChild(GroupNode, 'SY / FBL / ALG');
  AddParameter(PackedNode, 'Packed byte', 40, 1, HG_GLOBAL);
  AddParameter(PackedNode, 'LFO sync', 40, 1, HG_GLOBAL, 6, 1);
  AddParameter(PackedNode, 'Feedback', 40, 1, HG_GLOBAL, 3, 3);
  AddParameter(PackedNode, 'Algorithm', 40, 1, HG_GLOBAL, 0, 3);
  AddParameter(GroupNode, 'LFO speed', 41, 1, HG_GLOBAL);
  AddParameter(GroupNode, 'LFO delay', 42, 1, HG_GLOBAL);
  AddParameter(GroupNode, 'Pitch modulation depth', 43, 1, HG_GLOBAL);
  AddParameter(GroupNode, 'Amplitude modulation depth', 44, 1, HG_GLOBAL);
  PackedNode := FParamTree.Items.AddChild(GroupNode, 'PMS / AMS / LFW');
  AddParameter(PackedNode, 'Packed byte', 45, 1, HG_GLOBAL);
  AddParameter(PackedNode, 'PMS', 45, 1, HG_GLOBAL, 4, 3);
  AddParameter(PackedNode, 'AMS', 45, 1, HG_GLOBAL, 2, 2);
  AddParameter(PackedNode, 'LFO waveform', 45, 1, HG_GLOBAL, 0, 2);
  AddParameter(GroupNode, 'Transpose', 46, 1, HG_GLOBAL);
  AddParameter(GroupNode, 'Pitch bend range', 47, 1, HG_GLOBAL);
  PackedNode := FParamTree.Items.AddChild(GroupNode, 'CH / MO / SU / PO / PM');
  AddParameter(PackedNode, 'Packed byte', 48, 1, HG_GLOBAL);
  AddParameter(PackedNode, 'Chorus', 48, 1, HG_GLOBAL, 4, 1);
  AddParameter(PackedNode, 'Mono', 48, 1, HG_GLOBAL, 3, 1);
  AddParameter(PackedNode, 'Sustain', 48, 1, HG_GLOBAL, 2, 1);
  AddParameter(PackedNode, 'Portamento enable', 48, 1, HG_GLOBAL, 1, 1);
  AddParameter(PackedNode, 'Portamento mode', 48, 1, HG_GLOBAL, 0, 1);
  AddParameter(GroupNode, 'Portamento time', 49, 1, HG_GLOBAL);
  AddParameter(GroupNode, 'Foot controller volume', 50, 1, HG_GLOBAL);
  AddParameter(GroupNode, 'Mod wheel pitch', 51, 1, HG_GLOBAL);
  AddParameter(GroupNode, 'Mod wheel amplitude', 52, 1, HG_GLOBAL);
  AddParameter(GroupNode, 'Breath controller pitch', 53, 1, HG_GLOBAL);
  AddParameter(GroupNode, 'Breath controller amplitude', 54, 1, HG_GLOBAL);
  AddParameter(GroupNode, 'Breath controller pitch bias', 55, 1, HG_GLOBAL);
  AddParameter(GroupNode, 'Breath controller EG bias', 56, 1, HG_GLOBAL);

  GroupNode := FParamTree.Items.AddChild(Root, 'Voice name  [39-42]');
  for I := 0 to 9 do
    AddParameter(GroupNode, Format('Name character %d', [I + 1]),
      57 + I, 1, HG_NAME);

  GroupNode := FParamTree.Items.AddChild(Root, 'Pitch EG  [43-48]');
  for I := 0 to 5 do
    AddParameter(GroupNode, Format('Pitch EG byte %d', [I + 1]),
      67 + I, 1, HG_PEG);

  GroupNode := FParamTree.Items.AddChild(Root, 'AMEM / VMEM extension data  [49-53]');
  AddParameter(GroupNode, 'OP4 mode / fixed-range data', 73, 1, HG_AMEM);
  AddParameter(GroupNode, 'OP4 waveform / fine data', 74, 1, HG_AMEM);
  AddParameter(GroupNode, 'OP2 mode / fixed-range data', 75, 1, HG_AMEM);
  AddParameter(GroupNode, 'OP2 waveform / fine data', 76, 1, HG_AMEM);
  AddParameter(GroupNode, 'OP3 mode / fixed-range data', 77, 1, HG_AMEM);
  AddParameter(GroupNode, 'OP3 waveform / fine data', 78, 1, HG_AMEM);
  AddParameter(GroupNode, 'OP1 mode / fixed-range data', 79, 1, HG_AMEM);
  AddParameter(GroupNode, 'OP1 waveform / fine data', 80, 1, HG_AMEM);
  AddParameter(GroupNode, 'Reverb rate', 81, 1, HG_AMEM);
  AddParameter(GroupNode, 'Foot controller pitch', 82, 1, HG_AMEM);
  AddParameter(GroupNode, 'Foot controller amplitude', 83, 1, HG_AMEM);

  GroupNode := FParamTree.Items.AddChild(Root, 'Model-specific extended data  [54-64]');
  AddParameter(GroupNode, 'Aftertouch pitch', 84, 1, HG_EXTENDED);
  AddParameter(GroupNode, 'Aftertouch amplitude', 85, 1, HG_EXTENDED);
  AddParameter(GroupNode, 'Aftertouch pitch bias', 86, 1, HG_EXTENDED);
  AddParameter(GroupNode, 'Aftertouch EG bias', 87, 1, HG_EXTENDED);
  for I := 88 to 90 do
    AddParameter(GroupNode, Format('Reserved extension byte %d', [I]), I, 1, HG_EXTENDED);
  AddParameter(GroupNode, 'Effect preset', 91, 1, HG_EXTENDED);
  AddParameter(GroupNode, 'Effect time', 92, 1, HG_EXTENDED);
  AddParameter(GroupNode, 'Effect balance', 93, 1, HG_EXTENDED);
  AddParameter(GroupNode, 'Effect select', 94, 1, HG_EXTENDED);
  AddParameter(GroupNode, 'Balance', 95, 1, HG_EXTENDED);
  AddParameter(GroupNode, 'Output level', 96, 1, HG_EXTENDED);
  AddParameter(GroupNode, 'Stereo mix', 97, 1, HG_EXTENDED);
  AddParameter(GroupNode, 'Effect parameter 1', 98, 1, HG_EXTENDED);
  AddParameter(GroupNode, 'Effect parameter 2', 99, 1, HG_EXTENDED);
  AddParameter(GroupNode, 'Effect parameter 3', 100, 1, HG_EXTENDED);
  GroupNode := FParamTree.Items.AddChild(Root, 'Reserved / model-specific bytes  [65-7F]');
  for I := 101 to 127 do
    AddParameter(GroupNode, Format('Reserved byte %d', [I]), I, 1, HG_RESERVED);

  FParamTree.FullExpand;
end;

function TMainForm.FindParameterNodeForByte(AByteOffset: Integer): TTreeNode;
var
  I, BestLength: Integer;
  Node: TTreeNode;
  Desc: TParamDescriptor;
begin
  Result := nil;
  BestLength := MaxInt;
  for I := 0 to FParamTree.Items.Count - 1 do
  begin
    Node := FParamTree.Items[I];
    if Node.Data = nil then Continue;
    Desc := TParamDescriptor(Node.Data);
    if (Desc.BitLength = 0) and (AByteOffset >= Desc.Offset) and
       (AByteOffset < Desc.Offset + Desc.ByteLength) and
       (Desc.ByteLength < BestLength) then
    begin
      BestLength := Desc.ByteLength;
      Result := Node;
    end;
  end;
end;

procedure TMainForm.ParamTreeChange(Sender: TObject; Node: TTreeNode);
var
  Desc: TParamDescriptor;
  ByteIndex: Integer;
begin
  if FUpdatingSelection then Exit;
  if (Node = nil) or (Node.Data = nil) then
  begin
    FSelectedParamLength := 0;
    FHexGrid.Invalidate;
    Exit;
  end;
  Desc := TParamDescriptor(Node.Data);
  FSelectedParamOffset := Desc.Offset;
  FSelectedParamLength := Desc.ByteLength;
  ByteIndex := FHexBaseOffset + Desc.Offset;
  if (ByteIndex >= 0) and (ByteIndex < Length(FHexBytes)) then
  begin
    FUpdatingSelection := True;
    try
      FHexGrid.Row := 1 + (ByteIndex div 16);
      FHexGrid.Col := 1 + (ByteIndex mod 16);
      if FHexGrid.Row > 2 then FHexGrid.TopRow := FHexGrid.Row - 2;
    finally
      FUpdatingSelection := False;
    end;
  end;
  FHexGrid.Invalidate;
end;

procedure TMainForm.HexSelectCell(Sender: TObject; ACol, ARow: Integer;
  var CanSelect: Boolean);
var
  ByteIndex, LocalOffset: Integer;
  Node: TTreeNode;
begin
  CanSelect := True;
  if FUpdatingSelection or (ARow <= 0) or (ACol < 1) or (ACol > 16) then Exit;
  ByteIndex := (ARow - 1) * 16 + (ACol - 1);
  if (ByteIndex < 0) or (ByteIndex >= Length(FHexBytes)) then Exit;
  LocalOffset := ByteIndex - FHexBaseOffset;
  if (LocalOffset < 0) or (LocalOffset >= Length(FCurrentParamData)) then Exit;
  Node := FindParameterNodeForByte(LocalOffset);
  if Node <> nil then FParamTree.Selected := Node;
end;

procedure TMainForm.HexDrawCell(Sender: TObject; ACol, ARow: Integer;
  ARect: TRect; AState: TGridDrawState);
var
  ByteIndex, GroupID: Integer;
  Selected: Boolean;
  Txt: string;
begin
  Selected := False;
  GroupID := HG_OTHER;
  if (ARow > 0) and (ACol >= 1) and (ACol <= 16) then
  begin
    ByteIndex := (ARow - 1) * 16 + (ACol - 1);
    if ByteIndex < Length(FByteGroups) then GroupID := FByteGroups[ByteIndex];
    Selected := (FSelectedParamLength > 0) and
      (ByteIndex >= FHexBaseOffset + FSelectedParamOffset) and
      (ByteIndex < FHexBaseOffset + FSelectedParamOffset + FSelectedParamLength);
  end;

  if ARow = 0 then
    FHexGrid.Canvas.Brush.Color := clBtnFace
  else if ACol = 0 then
    FHexGrid.Canvas.Brush.Color := clBtnFace
  else if ACol = 17 then
    FHexGrid.Canvas.Brush.Color := clWindow
  else if Selected then
    FHexGrid.Canvas.Brush.Color := clHighlight
  else
    FHexGrid.Canvas.Brush.Color := GroupColor(GroupID);

  FHexGrid.Canvas.FillRect(ARect);
  if Selected then FHexGrid.Canvas.Font.Color := clHighlightText
  else FHexGrid.Canvas.Font.Color := clWindowText;
  if (ARow = 0) or (ACol = 0) or (ACol = 17) then
    FHexGrid.Canvas.Font.Style := [fsBold]
  else
    FHexGrid.Canvas.Font.Style := [];
  Txt := FHexGrid.Cells[ACol, ARow];
  FHexGrid.Canvas.TextRect(ARect, ARect.Left + 4, ARect.Top + 3, Txt);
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

procedure TMainForm.AnalyzeClick(Sender: TObject);
begin
  LoadSelectedFile;
end;

procedure TMainForm.ListBankClick(Sender: TObject);
begin
  LoadSelectedFile;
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
  if (FSelectedFile = '') or not FileExists(FSelectedFile) then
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
    S.LoadFromFile(FSelectedFile);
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
  I, LoadedCount: Integer;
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
    LoadedCount := 0;
    for I := 0 to Files.Count - 1 do
    begin
      if LoadedCount = 32 then Break;
      S.Clear;
      S.LoadFromFile(Files[I]);
      if not LoadVoiceStrict(S, Voice) then
        raise Exception.Create('Invalid or non-4OP voice file: ' + Files[I]);
      Voice.Model := SelectedModel;
      Inc(LoadedCount);
      Bank.SetVoice(LoadedCount, Voice);
    end;
    Bank.SaveBankToSysExFile(OutFile);
    FLog.Clear;
    FLog.Lines.Add('Created: ' + ExpandFileName(OutFile));
    FLog.Lines.Add('Voices loaded: ' + IntToStr(LoadedCount));
    if LoadedCount < 32 then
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
  if (FSelectedFile = '') or not FileExists(FSelectedFile) then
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
  if SameText(ExpandFileName(FSelectedFile), ExpandFileName(OutFile)) then
  begin
    FLog.Lines.Add('Input and output paths must be different.');
    Exit;
  end;

  S := TMemoryStream.Create;
  OutStream := TMemoryStream.Create;
  Report := TStringList.Create;
  try
    S.LoadFromFile(FSelectedFile);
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
    Report.Free;
    OutStream.Free;
    S.Free;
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
  if (FSelectedFile = '') or not FileExists(FSelectedFile) then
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
  if SameText(ExpandFileName(FSelectedFile), ExpandFileName(OutFile)) then
  begin
    FLog.Lines.Add('Input and output paths must be different.');
    Exit;
  end;

  S := TMemoryStream.Create;
  OutStream := TMemoryStream.Create;
  Voice := T4OPVoiceContainer.Create;
  Report := TStringList.Create;
  try
    S.LoadFromFile(FSelectedFile);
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
      FLog.Lines.Add('Normalization refused: ' + E.Message);
  end;
  Report.Free;
  Voice.Free;
  OutStream.Free;
  S.Free;
end;

end.
