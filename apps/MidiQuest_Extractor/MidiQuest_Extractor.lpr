program MidiQuest_Extractor;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, StrUtils, untBinaryUtils, untContainerScanner, untSysExScanner, untSMFScanner, untSHA256, untZipArchive, untSQZArchive, untMQDriverFormats, untMQInstrumentINI, untMQInstrumentINICompare, untMQSQLBLibrary, untMQFormBankExtract, untMQFormBankProfile, untMQFormBankCompare, untMQDirectoryCompare;

procedure WriteChunk(AInput: TStream; const C: TContainerChunk;
  const AOutputDir: string; AIndex: Integer);
var
  OutStream: TFileStream;
  Name: string;
begin
  if C.DataSize <= 0 then Exit;
  ForceDirectories(AOutputDir);
  Name := IncludeTrailingPathDelimiter(AOutputDir) +
    Format('chunk_%4.4d_%s.bin', [AIndex, IntToHex(C.Offset, 8) + '_' + String(C.ID)]);
  OutStream := TFileStream.Create(Name, fmCreate);
  try
    AInput.Position := C.DataOffset;
    OutStream.CopyFrom(AInput, C.DataSize);
  finally
    OutStream.Free;
  end;
end;

procedure RunZipList(const AFileName: string);
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    ListZipArchive(AFileName, L);
    Write(L.Text);
  finally
    L.Free;
  end;
end;

procedure RunSQZList(const AFileName: string);
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    ListSQZArchive(AFileName, L);
    Write(L.Text);
  finally
    L.Free;
  end;
end;

procedure RunMQINIInspect(const AFileName: string);
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    InspectMQInstrumentINI(AFileName, L);
    WriteLn(L.Text);
  finally
    L.Free;
  end;
end;

procedure RunMQINICompare;
var
  Files: array of string;
  Report: TStringList;
  I: Integer;
begin
  if ParamCount < 3 then
    raise Exception.Create('At least two INI files are required');
  SetLength(Files, ParamCount - 1);
  for I := 2 to ParamCount do
    Files[I - 2] := ParamStr(I);
  Report := TStringList.Create;
  try
    CompareMQInstrumentINIFiles(Files, Report);
    WriteLn(Report.Text);
  finally
    Report.Free;
  end;
end;

procedure RunMQInspect(const AFileName: string);
var
  Input: TFileStream;
  L: TStringList;
begin
  Input := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  L := TStringList.Create;
  try
    InspectMQDriverFile(Input, L);
    WriteLn(L.Text);
  finally
    L.Free;
    Input.Free;
  end;
end;

procedure RunChunkList(const AFileName: string);
var
  Input: TFileStream;
  Chunks: TContainerChunks;
  I: Integer;
  ContainerType: AnsiString;
  L: TStringList;
begin
  Input := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  L := TStringList.Create;
  try
    ScanChunkContainers(Input, Chunks);
    L.Add('Format=GenericChunkInventory');
    L.Add('File=' + ExpandFileName(AFileName));
    L.Add('FileSize=' + IntToStr(Input.Size));
    L.Add('ChunkCount=' + IntToStr(Length(Chunks)));
    for I := 0 to High(Chunks) do
    begin
      ContainerType := '';
      if Chunks[I].IsContainer and (Chunks[I].DataSize >= 4) then
        if ReadFourCC(Input, Chunks[I].DataOffset, ContainerType) then ;
      L.Add(Format('CHUNK index=%d id="%s" type="%s" offset=%d data_offset=%d data_size=%d parent=%d depth=%d container=%s endian=%s warning="%s"',
        [I, String(Chunks[I].ID), String(ContainerType), Chunks[I].Offset,
         Chunks[I].DataOffset, Chunks[I].DataSize, Chunks[I].ParentIndex,
         Chunks[I].Depth, BoolToStr(Chunks[I].IsContainer, True),
         IfThen(Chunks[I].BigEndianSize, 'BE', 'LE'), Chunks[I].Warning]));
    end;
    WriteLn(L.Text);
  finally
    L.Free;
    Input.Free;
  end;
end;

procedure RunFormBankProfile(const AFileName: string);
var
  Input: TFileStream;
  Report: TStringList;
begin
  Input := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  Report := TStringList.Create;
  try
    ProfileFormBankRecords(Input, Report);
    WriteLn(Report.Text);
  finally
    Report.Free;
    Input.Free;
  end;
end;

procedure RunFormBankCompare(const ADirectory: string);
var
  Report: TStringList;
begin
  Report := TStringList.Create;
  try
    CompareFormBankPayloadDirectory(ADirectory, Report);
    WriteLn(Report.Text);
  finally
    Report.Free;
  end;
end;

procedure RunDirectoryCompare(const ALeftDir, ARightDir: string);
var
  Report: TStringList;
begin
  Report := TStringList.Create;
  try
    CompareDirectories(ALeftDir, ARightDir, Report);
    WriteLn(Report.Text);
  finally
    Report.Free;
  end;
end;

procedure RunFormBankExtract(const AFileName, AOutputDir: string);
var
  Input: TFileStream;
  Report: TStringList;
begin
  Input := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  Report := TStringList.Create;
  try
    ExtractFormBankRecords(Input, AOutputDir, Report);
    Report.SaveToFile(IncludeTrailingPathDelimiter(AOutputDir) + 'form_bank_manifest.txt');
    WriteLn(Report.Text);
  finally
    Report.Free;
    Input.Free;
  end;
end;

procedure RunSQLBExtract(const AFileName, AOutputDir: string);
var
  Input: TFileStream;
  Report: TStringList;
begin
  Input := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  Report := TStringList.Create;
  try
    ExtractSQLBLibrary(Input, AOutputDir, Report);
    Report.SaveToFile(IncludeTrailingPathDelimiter(AOutputDir) + 'sqlb_manifest.txt');
    WriteLn(Report.Text);
  finally
    Report.Free;
    Input.Free;
  end;
end;

procedure PrintUsage;
begin
  WriteLn('MidiQuest_Extractor <input-file> <output-directory>');
  WriteLn('MidiQuest_Extractor --scan-only <input-file>');
  WriteLn('MidiQuest_Extractor --zip-list <archive.zip>');
  WriteLn('MidiQuest_Extractor --zip-extract <archive.zip> <output-directory>');
  WriteLn('MidiQuest_Extractor --sqz-list <module.sqz>');
  WriteLn('MidiQuest_Extractor --sqz-extract <module.sqz> <output-directory>');
  WriteLn('MidiQuest_Extractor --mq-inspect <driver-resource-file>');
  WriteLn('MidiQuest_Extractor --mq-ini-inspect <instrument.ini>');
  WriteLn('MidiQuest_Extractor --mq-ini-compare <ini1> <ini2> [ini3 ...]');
  WriteLn('MidiQuest_Extractor --sqlb-extract <library.sql> <output-directory>');
  WriteLn('MidiQuest_Extractor --form-bank-extract <input-file> <output-directory>');
  WriteLn('MidiQuest_Extractor --form-bank-profile <input-file>');
  WriteLn('MidiQuest_Extractor --form-bank-compare <extracted-payload-directory>');
  WriteLn('MidiQuest_Extractor --directory-compare <left-directory> <right-directory>');
  WriteLn('MidiQuest_Extractor --chunk-list <input-file>');
  WriteLn('MidiQuest_Extractor --help');
end;

procedure Run;
var
  InputName, OutputDir, OutName: string;
  Input: TFileStream;
  Chunks: TContainerChunks;
  Frames: TSysExFrames;
  Manifest: TStringList;
  I: Integer;
  ScanOnly: Boolean;
  SysExOut: TFileStream;
  RawOut: TFileStream;
  MIDIInfo: TSMFInfo;
  MIDIEvents: TSMFSysExEvents;
  MIDIOut: TFileStream;
begin
  ScanOnly := (ParamCount >= 2) and (ParamStr(1) = '--scan-only');
  if ScanOnly then InputName := ParamStr(2)
  else if ParamCount >= 2 then
  begin
    InputName := ParamStr(1);
    OutputDir := ParamStr(2);
  end
  else
  begin
    PrintUsage;
    Halt(2);
  end;

  if not FileExists(InputName) then
  begin
    WriteLn(StdErr, 'Input file not found: ', InputName);
    Halt(2);
  end;

  Input := TFileStream.Create(InputName, fmOpenRead or fmShareDenyNone);
  Manifest := TStringList.Create;
  try
    ScanChunkContainers(Input, Chunks);
    ScanStandardMIDI(Input, MIDIInfo, MIDIEvents);
    if MIDIInfo.IsStandardMIDI then
      SetLength(Frames, 0) // SMF track events are extracted by their length fields below.
    else
      ScanSysEx(Input, Frames, True);
    if not ScanOnly then
    begin
      ForceDirectories(IncludeTrailingPathDelimiter(OutputDir) + 'raw');
      RawOut := TFileStream.Create(IncludeTrailingPathDelimiter(OutputDir) +
        'raw' + PathDelim + 'original_container.bin', fmCreate);
      try
        Input.Position := 0;
        RawOut.CopyFrom(Input, Input.Size);
      finally
        RawOut.Free;
      end;
    end;
    Manifest.Add('MidiQuest/container forensic extraction report');
    Manifest.Add('Input=' + ExpandFileName(InputName));
    Manifest.Add('Size=' + IntToStr(Input.Size));
    Manifest.Add('SHA256=' + SHA256StreamHex(Input));
    Manifest.Add('ContainerChunks=' + IntToStr(Length(Chunks)));
    Manifest.Add('SysExFrames=' + IntToStr(Length(Frames)));
    Manifest.Add('StandardMIDI=' + BoolToStr(MIDIInfo.IsStandardMIDI, True));
    if MIDIInfo.IsStandardMIDI then
      Manifest.Add(Format('SMF header_offset=%d format=%d tracks=%d division=%d',
        [MIDIInfo.HeaderOffset, MIDIInfo.FormatType, MIDIInfo.TrackCount, MIDIInfo.Division]));
    if MIDIInfo.Warning <> '' then Manifest.Add('SMF warning=' + MIDIInfo.Warning);
    if not ScanOnly then Manifest.Add('OriginalCopy=raw/original_container.bin');
    Manifest.Add('');
    for I := 0 to High(Chunks) do
    begin
      Manifest.Add(Format('CHUNK %d ID="%s" offset=%d data_offset=%d size=%d parent=%d depth=%d container=%s warning="%s"',
        [I, String(Chunks[I].ID), Chunks[I].Offset, Chunks[I].DataOffset,
         Chunks[I].DataSize, Chunks[I].ParentIndex, Chunks[I].Depth,
         BoolToStr(Chunks[I].IsContainer, True), Chunks[I].Warning]));
      if not ScanOnly then
        WriteChunk(Input, Chunks[I], IncludeTrailingPathDelimiter(OutputDir) + 'chunks', I);
    end;
    Manifest.Add('');
    for I := 0 to High(Frames) do
    begin
      Manifest.Add(Format('SYSEX %d offset=%d length=%d terminated=%s seven_bit_data=%s',
        [I, Frames[I].Offset, Frames[I].Length,
         BoolToStr(Frames[I].Terminated, True),
         BoolToStr(Frames[I].SevenBitData, True)]));
      if not ScanOnly then
      begin
        ForceDirectories(IncludeTrailingPathDelimiter(OutputDir) + 'sysex');
        OutName := IncludeTrailingPathDelimiter(OutputDir) + 'sysex' +
          PathDelim + Format('sysex_%4.4d_%s.syx',
          [I, IntToHex(Frames[I].Offset, 8)]);
        SysExOut := TFileStream.Create(OutName, fmCreate);
        try
          Input.Position := Frames[I].Offset;
          SysExOut.CopyFrom(Input, Frames[I].Length);
        finally
          SysExOut.Free;
        end;
      end;
    end;
    Manifest.Add('');
    for I := 0 to High(MIDIEvents) do
    begin
      Manifest.Add(Format('MIDI_SYSEX %d track=%d status=$%.2x offset=%d data_offset=%d data_length=%d terminated=%s seven_bit=%s',
        [I, MIDIEvents[I].TrackIndex, MIDIEvents[I].StatusByte,
         MIDIEvents[I].Offset, MIDIEvents[I].DataOffset, MIDIEvents[I].DataLength,
         BoolToStr(MIDIEvents[I].Terminated, True),
         BoolToStr(MIDIEvents[I].SevenBitData, True)]));
      if not ScanOnly then
      begin
        ForceDirectories(IncludeTrailingPathDelimiter(OutputDir) + 'midi_sysex');
        if (MIDIEvents[I].StatusByte = $F0) and MIDIEvents[I].Terminated and
           MIDIEvents[I].SevenBitData then
          OutName := IncludeTrailingPathDelimiter(OutputDir) + 'midi_sysex' +
            PathDelim + Format('midi_sysex_%4.4d_track_%2.2d_%s.syx',
            [I, MIDIEvents[I].TrackIndex, IntToHex(MIDIEvents[I].Offset, 8)])
        else
          OutName := IncludeTrailingPathDelimiter(OutputDir) + 'midi_sysex' +
            PathDelim + Format('midi_sysex_%4.4d_track_%2.2d_%s.bin',
            [I, MIDIEvents[I].TrackIndex, IntToHex(MIDIEvents[I].Offset, 8)]);
        MIDIOut := TFileStream.Create(OutName, fmCreate);
        try
          MIDIOut.WriteByte(MIDIEvents[I].StatusByte);
          Input.Position := MIDIEvents[I].DataOffset;
          MIDIOut.CopyFrom(Input, MIDIEvents[I].DataLength);
        finally
          MIDIOut.Free;
        end;
      end;
    end;
    if not ScanOnly then
    begin
      ForceDirectories(OutputDir);
      Manifest.SaveToFile(IncludeTrailingPathDelimiter(OutputDir) + 'manifest.txt');
      WriteLn('Extracted ', Length(Frames), ' raw SysEx frame(s), ',
        Length(MIDIEvents), ' SMF SysEx event(s), inspected ',
        Length(Chunks), ' chunk(s).');
    end
    else
      WriteLn(Manifest.Text);
  finally
    Manifest.Free;
    Input.Free;
  end;
end;

begin
  try
    if (ParamCount = 1) and ((ParamStr(1) = '--help') or
       (ParamStr(1) = '-h')) then
      PrintUsage
    else if (ParamCount = 2) and (ParamStr(1) = '--zip-list') then
    begin
      RunZipList(ParamStr(2));
    end
    else if (ParamCount = 2) and (ParamStr(1) = '--mq-ini-inspect') then
      RunMQINIInspect(ParamStr(2))
    else if (ParamCount >= 3) and (ParamStr(1) = '--mq-ini-compare') then
      RunMQINICompare
    else if (ParamCount = 2) and (ParamStr(1) = '--mq-inspect') then
      RunMQInspect(ParamStr(2))
    else if (ParamCount = 2) and (ParamStr(1) = '--sqz-list') then
      RunSQZList(ParamStr(2))
    else if (ParamCount = 3) and (ParamStr(1) = '--sqz-extract') then
    begin
      ExtractSQZArchive(ParamStr(2), ParamStr(3));
      WriteLn('SQZ module extracted to ', ExpandFileName(ParamStr(3)));
    end
    else if (ParamCount = 3) and (ParamStr(1) = '--zip-extract') then
    begin
      ExtractZipArchive(ParamStr(2), ParamStr(3));
      WriteLn('ZIP archive extracted to ', ExpandFileName(ParamStr(3)));
    end
    else if (ParamCount = 3) and (ParamStr(1) = '--sqlb-extract') then
      RunSQLBExtract(ParamStr(2), ParamStr(3))
    else if (ParamCount = 2) and (ParamStr(1) = '--form-bank-profile') then
      RunFormBankProfile(ParamStr(2))
    else if (ParamCount = 2) and (ParamStr(1) = '--form-bank-compare') then
      RunFormBankCompare(ParamStr(2))
    else if (ParamCount = 3) and (ParamStr(1) = '--directory-compare') then
      RunDirectoryCompare(ParamStr(2), ParamStr(3))
    else if (ParamCount = 3) and (ParamStr(1) = '--form-bank-extract') then
      RunFormBankExtract(ParamStr(2), ParamStr(3))
    else if (ParamCount = 2) and (ParamStr(1) = '--chunk-list') then
      RunChunkList(ParamStr(2))
    else
      Run;
  except
    on E: Exception do
    begin
      WriteLn(StdErr, E.ClassName, ': ', E.Message);
      Halt(1);
    end;
  end;
end.
