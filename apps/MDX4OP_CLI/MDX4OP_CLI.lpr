program MDX4OP_CLI;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, TypInfo, Process, untSysExScanner, untSafeFileUtils,
  untYamaha4OPSysEx, untYamaha4OPValidation, untYamaha4OPProfiles,
  untYamaha4OPIdentify,
  unt4OPVoice, unt4OPBank, untYamaha4OPRepair, untTXImport;

procedure Help;
begin
  WriteLn('MDX4OP_CLI - Yamaha 4OP SysEx inspection toolkit');
  WriteLn;
  WriteLn('Usage:');
  WriteLn('  MDX4OP_CLI --help');
  WriteLn('  MDX4OP_CLI --info <file>');
  WriteLn('  MDX4OP_CLI --scan-sysex <file>');
  WriteLn('  MDX4OP_CLI --yamaha4op <file>');
  WriteLn('  MDX4OP_CLI --validate-v50 <file>');
  WriteLn('  MDX4OP_CLI --batch <directory>');
  WriteLn('  MDX4OP_CLI --voices <bank-file>');
  WriteLn('  MDX4OP_CLI --import-tx <source-file> <output-dir> [model]');
  WriteLn('  MDX4OP_CLI --import-fb01 <input.tfi|input.vgi> <output-dir> [model]');
  WriteLn('  MDX4OP_CLI --import-txconvert <input.tfi|input.vgi> <output-dir> [model] (legacy alias)');
  WriteLn('  MDX4OP_CLI --split <bank-file> <output-dir> [model]');
  WriteLn('  MDX4OP_CLI --join <input-dir> <output-file> [model]');
  WriteLn('  MDX4OP_CLI --hash <voice-file> [level]');
  WriteLn('  MDX4OP_CLI --compare <voice1.syx> <voice2.syx> [level]');
  WriteLn('  MDX4OP_CLI --dupes <directory> [level]');
  WriteLn('  MDX4OP_CLI --normalize-v50 <input.syx> <output.syx>');
  WriteLn('  MDX4OP_CLI --repair-checksums <input-file> <output-file>');
  WriteLn;
  WriteLn('--validate-v50 applies the V50 reference ranges to VCED payloads.');
  WriteLn('Do not use it as a TX81Z or DX11 range validator.');
  WriteLn('--import-tx uses the independent Pascal format adapters.');
  WriteLn('--import-fb01 uses the separate native Free Pascal FB-01 converter;');
  WriteLn('--import-txconvert is retained as a legacy alias for TFI/VGI only.');
  WriteLn('Inspection commands are read-only. Repair, normalization, split and join');
  WriteLn('write only to explicit output paths and preserve the input files.');
end;

procedure AnalyzeFile(const FileName: string; AYamahaOnly, AValidateV50: Boolean);
var
  Stream: TFileStream;
  Frames: TSysExFrames;
  Dumps: TYamaha4OPDumps;
  ModelID: TYamaha4OPModelIdentification;
  Report: TStringList;
  I, J: Integer;
  Status: string;
  IsValid: Boolean;
begin
  if not FileExists(FileName) then
    raise Exception.Create('File not found: ' + FileName);
  Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  Report := TStringList.Create;
  try
    ScanSysEx(Stream, Frames, True);
    WriteLn('File: ', ExpandFileName(FileName));
    WriteLn('Size: ', Stream.Size);
    if not AYamahaOnly then
    begin
      WriteLn('SysEx frames: ', Length(Frames));
      for I := 0 to High(Frames) do
      begin
        if not Frames[I].Terminated then Status := 'unterminated'
        else if not Frames[I].SevenBitData then Status := 'non-7-bit data'
        else Status := 'terminated';
        WriteLn(Format('  Frame #%d offset=%d length=%d: %s',
          [I + 1, Frames[I].Offset, Frames[I].Length, Status]));
      end;
    end;

    ScanYamaha4OP(Stream, Dumps, True);
    IdentifyYamaha4OPModel(Stream, Dumps, ModelID);
    WriteLn('Recognized Yamaha 4-OP / extension structures: ', Length(Dumps));
    if ModelID.ModelIdentified then
      WriteLn(Format('Most likely source model: %s (%s confidence)',
        [ModelName(ModelID.BestModel),
         GetEnumName(TypeInfo(TYamaha4OPIdentificationConfidence),
           Ord(ModelID.Confidence))]))
    else
      WriteLn('Most likely source model: inconclusive');
    if ModelID.VoiceRecordCount > 0 then
      WriteLn(Format('Voice count: %d total; %d non-INIT; %d INIT',
        [ModelID.VoiceRecordCount, ModelID.NonInitVoiceCount,
         ModelID.InitVoiceCount]));
    WriteLn('Identification evidence: ', ModelID.Evidence);
    WriteLn('Candidate scores: ', ModelID.CandidateSummary);
    for I := 0 to High(Dumps) do
    begin
      WriteLn(Format('  offset=%d format=$%.2x channel=%d declared=%d actual=%d status=%s; %s',
        [Dumps[I].Offset, Dumps[I].FormatByte, Dumps[I].Channel,
         Dumps[I].DeclaredDataLength, Dumps[I].ActualDataLength,
         GetEnumName(TypeInfo(TYamaha4OPParseStatus), Ord(Dumps[I].Status)),
         Dumps[I].Detail]));
      if AValidateV50 and (Dumps[I].Kind = ydkVCED) and
         (Dumps[I].Status = ypsValid) then
      begin
        Report.Clear;
        IsValid := ValidateV50VCEDStream(Stream, Dumps[I].Offset, Report);
        if IsValid then WriteLn('    V50 VCED parameter ranges: OK')
        else
        begin
          WriteLn('    V50 VCED parameter range warnings:');
          for J := 0 to Report.Count - 1 do WriteLn('      ', Report[J]);
        end;
      end;
    end;
  finally
    Report.Free;
    Stream.Free;
  end;
end;

function ParseModel(const AText: string; out AModel: TYamaha4OPModel): Boolean;
var S: string;
begin
  S := LowerCase(Trim(AText));
  Result := True;
  if S = 'dx21' then AModel := ymDX21
  else if S = 'tx81z' then AModel := ymTX81Z
  else if S = 'dx11' then AModel := ymDX11
  else if S = 'v50' then AModel := ymV50
  else Result := False;
end;

function LoadBank(AStream: TMemoryStream; ABank: T4OPBankContainer): Boolean;
var Dumps: TYamaha4OPDumps; I: Integer;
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

procedure ListVoices(const AFileName: string);
var S: TMemoryStream; Bank: T4OPBankContainer; I: Integer;
begin
  S := TMemoryStream.Create; Bank := T4OPBankContainer.Create;
  try
    S.LoadFromFile(AFileName);
    if not LoadBank(S, Bank) then
      raise Exception.Create('No valid 4096-byte Yamaha 4OP VMEM bank found');
    for I := 1 to 32 do
      WriteLn(Format('%2.2d  %s', [I, Bank.GetVoiceName(I)]));
  finally Bank.Free; S.Free; end;
end;

procedure SplitBank(const AFileName, AOutputDir: string; AModel: TYamaha4OPModel);
var
  S, VoiceStream: TMemoryStream;
  Bank: T4OPBankContainer;
  Voice: T4OPVoiceContainer;
  Policy: TYamaha4OPExtensionPolicy;
  Manifest: TStringList;
  I: Integer;
  VoiceName, OutputName: string;
begin
  S := TMemoryStream.Create; VoiceStream := TMemoryStream.Create;
  Bank := T4OPBankContainer.Create; Voice := T4OPVoiceContainer.Create;
  Manifest := TStringList.Create;
  try
    S.LoadFromFile(AFileName);
    if not LoadBank(S, Bank) then
      raise Exception.Create('No valid 4096-byte Yamaha 4OP VMEM bank found');
    ForceDirectories(AOutputDir);
    Policy := GetExtensionPolicy(AModel);
    Manifest.Add('VoiceIndex=Filename=VoiceName');
    for I := 1 to 32 do
    begin
      if not Bank.GetVoice(I, Voice) then
        raise Exception.CreateFmt('Unable to read voice %d', [I]);
      Voice.Model := AModel;
      Voice.HasACED := Policy.HasACED;
      Voice.HasACED2 := Policy.HasACED2;
      Voice.HasACED3 := Policy.HasACED3;
      Voice.HasDELAY := False;
      Voice.HasEFEDS := False;
      VoiceName := Trim(Voice.GetVoiceName);
      if VoiceName = '' then VoiceName := 'Unnamed';
      OutputName := IncludeTrailingPathDelimiter(AOutputDir) +
        Format('%.2d_', [I]) + SafeFileName(VoiceName) + '.syx';
      Voice.SysExVoiceToStream(1, VoiceStream);
      VoiceStream.SaveToFile(OutputName);
      Manifest.Add(Format('%.2d=%s=%s', [I, ExtractFileName(OutputName), VoiceName]));
    end;
    Manifest.SaveToFile(IncludeTrailingPathDelimiter(AOutputDir) + 'voices.lst');
    WriteLn('Split 32 voices into ', ExpandFileName(AOutputDir));
  finally
    Manifest.Free; Voice.Free; Bank.Free; VoiceStream.Free; S.Free;
  end;
end;

function LoadVoiceStrict(AStream: TMemoryStream;
  AVoice: T4OPVoiceContainer): Boolean; forward;

procedure JoinVoices(const AInputDir, AOutputFile: string; AModel: TYamaha4OPModel);
var
  Files: TStringList; Bank: T4OPBankContainer; Voice: T4OPVoiceContainer;
  S: TMemoryStream; I, Loaded: Integer;
begin
  if not DirectoryExists(AInputDir) then
    raise Exception.Create('Input directory not found: ' + AInputDir);
  Files := TStringList.Create; Bank := T4OPBankContainer.Create;
  Voice := T4OPVoiceContainer.Create; S := TMemoryStream.Create;
  try
    FindFilesRecursive(AInputDir, '*.syx', Files);
    for I := Files.Count - 1 downto 0 do
      if SameText(ExpandFileName(Files[I]), ExpandFileName(AOutputFile)) then
        Files.Delete(I);
    Files.Sort;
    if Files.Count = 0 then raise Exception.Create('No .syx voice files found');
    if Files.Count > 32 then
      WriteLn('Warning: found ', Files.Count, ' files; only the first 32 sorted files will be used.');
    Loaded := 0;
    for I := 0 to Files.Count - 1 do
    begin
      if Loaded = 32 then Break;
      S.Clear; S.LoadFromFile(Files[I]);
      if not LoadVoiceStrict(S, Voice) then
        raise Exception.Create('Not a recognized 4OP voice file: ' + Files[I]);
      Voice.Model := AModel;
      Inc(Loaded);
      if not Bank.SetVoice(Loaded, Voice) then
        raise Exception.CreateFmt('Unable to assign voice %d', [Loaded]);
    end;
    Bank.SaveBankToSysExFile(AOutputFile);
    WriteLn('Created VMEM bank with ', Loaded, ' supplied voice(s).');
    if Loaded < 32 then WriteLn('Remaining slots contain initialized default voices.');
  finally S.Free; Voice.Free; Bank.Free; Files.Free; end;
end;

function LoadVoiceStrict(AStream: TMemoryStream;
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

procedure HashVoice(const AFileName: string; ALevel: Integer);
var S: TMemoryStream; Voice: T4OPVoiceContainer;
begin
  if (ALevel < 1) or (ALevel > 4) then
    raise Exception.Create('Hash level must be between 1 and 4');
  S := TMemoryStream.Create; Voice := T4OPVoiceContainer.Create;
  try
    S.LoadFromFile(AFileName);
    if not LoadVoiceStrict(S, Voice) then
      raise Exception.Create('Not a recognized Yamaha 4OP voice file');
    WriteLn(Voice.CalculateHash(ALevel));
  finally Voice.Free; S.Free; end;
end;

procedure CompareVoiceFiles(const AFile1, AFile2: string; ALevel: Integer);
var
  S1, S2: TMemoryStream;
  V1, V2: T4OPVoiceContainer;
  B1, B2: array of Byte;
  H1, H2: string;
  I, Differences, MinLength: Integer;
begin
  if (ALevel < 1) or (ALevel > 4) then
    raise Exception.Create('Hash level must be between 1 and 4');
  S1 := TMemoryStream.Create; S2 := TMemoryStream.Create;
  V1 := T4OPVoiceContainer.Create; V2 := T4OPVoiceContainer.Create;
  try
    S1.LoadFromFile(AFile1); S2.LoadFromFile(AFile2);
    if not LoadVoiceStrict(S1, V1) then
      raise Exception.Create('Invalid Yamaha 4OP voice: ' + AFile1);
    if not LoadVoiceStrict(S2, V2) then
      raise Exception.Create('Invalid Yamaha 4OP voice: ' + AFile2);
    H1 := V1.CalculateHash(ALevel); H2 := V2.CalculateHash(ALevel);
    S1.Clear; S2.Clear;
    V1.Save_VMEM_ToStream(S1); V2.Save_VMEM_ToStream(S2);
    SetLength(B1, S1.Size); SetLength(B2, S2.Size);
    S1.Position := 0; S2.Position := 0;
    if Length(B1) > 0 then S1.ReadBuffer(B1[0], Length(B1));
    if Length(B2) > 0 then S2.ReadBuffer(B2[0], Length(B2));
    Differences := Abs(Length(B1) - Length(B2));
    MinLength := Length(B1);
    if Length(B2) < MinLength then MinLength := Length(B2);
    for I := 0 to MinLength - 1 do
      if B1[I] <> B2[I] then Inc(Differences);
    WriteLn('Voice 1: ', AFile1);
    WriteLn('Voice 2: ', AFile2);
    if H1 = H2 then WriteLn('Fingerprints match at level ', ALevel)
    else WriteLn('Fingerprints differ at level ', ALevel);
    WriteLn('Packed VMEM byte differences: ', Differences);
  finally
    V2.Free; V1.Free; S2.Free; S1.Free;
  end;
end;

procedure FindDuplicateVoices(const ADirectory: string; ALevel: Integer);
var
  Files, Entries: TStringList;
  S: TMemoryStream;
  Voice: T4OPVoiceContainer;
  I, J, InvalidCount: Integer;
  Hash: string;
  Found: Boolean;
begin
  if (ALevel < 1) or (ALevel > 4) then
    raise Exception.Create('Hash level must be between 1 and 4');
  if not DirectoryExists(ADirectory) then
    raise Exception.Create('Directory not found: ' + ADirectory);
  Files := TStringList.Create; Entries := TStringList.Create;
  S := TMemoryStream.Create; Voice := T4OPVoiceContainer.Create;
  try
    FindFilesRecursive(ADirectory, '*.syx', Files);
    Files.Sort;
    Entries.NameValueSeparator := '=';
    InvalidCount := 0;
    for I := 0 to Files.Count - 1 do
    begin
      S.Clear; S.LoadFromFile(Files[I]);
      if LoadVoiceStrict(S, Voice) then
      begin
        Hash := Voice.CalculateHash(ALevel);
        Entries.Add(Hash + '=' + Files[I]);
      end
      else Inc(InvalidCount);
    end;
    Entries.Sort;
    Found := False;
    I := 0;
    while I < Entries.Count do
    begin
      J := I + 1;
      while (J < Entries.Count) and (Entries.Names[J] = Entries.Names[I]) do Inc(J);
      if J - I > 1 then
      begin
        Found := True;
        WriteLn('Duplicate group (level ', ALevel, '): ', Entries.Names[I]);
        while I < J do
        begin
          WriteLn('  ', Entries.ValueFromIndex[I]);
          Inc(I);
        end;
      end
      else Inc(I);
    end;
    if not Found then WriteLn('No duplicate voice fingerprints found.');
    WriteLn('Valid voices: ', Entries.Count, '; skipped invalid files: ', InvalidCount);
  finally
    Voice.Free; S.Free; Entries.Free; Files.Free;
  end;
end;

procedure NormalizeV50File(const AInputFile, AOutputFile: string);
var
  S, OutStream: TMemoryStream;
  Voice: T4OPVoiceContainer;
  Dumps: TYamaha4OPDumps;
  Report: TStringList;
  I, VCEDCount: Integer;
begin
  if SameText(ExpandFileName(AInputFile), ExpandFileName(AOutputFile)) then
    raise Exception.Create('Input and output paths must be different');
  S := TMemoryStream.Create; OutStream := TMemoryStream.Create;
  Voice := T4OPVoiceContainer.Create; Report := TStringList.Create;
  try
    S.LoadFromFile(AInputFile);
    ScanYamaha4OP(S, Dumps, True);
    VCEDCount := 0;
    for I := 0 to High(Dumps) do
    begin
      if Dumps[I].Status <> ypsValid then
        raise Exception.Create('Input contains an invalid Yamaha dump: ' + Dumps[I].Detail);
      if Dumps[I].Kind = ydkVCED then Inc(VCEDCount);
      if Dumps[I].Kind = ydkUniversalExtension then
        if not ((Dumps[I].ExtensionID = 'LM  8976AE') or
                (Dumps[I].ExtensionID = 'LM  8023AE') or
                (Dumps[I].ExtensionID = 'LM  8073AE')) then
          raise Exception.Create('Refusing to discard non-V50/unknown extension ' +
            Dumps[I].ExtensionID);
    end;
    if VCEDCount <> 1 then
      raise Exception.CreateFmt('Expected exactly one VCED voice, found %d', [VCEDCount]);
    if not LoadVoiceStrict(S, Voice) then
      raise Exception.Create('Unable to load a complete Yamaha 4OP voice');
    Voice.Model := ymV50;
    if not NormalizeV50Voice(Voice, Report) then
      raise Exception.Create('V50 normalization failed');
    Voice.SysExVoiceToStream(1, OutStream);
    OutStream.SaveToFile(AOutputFile);
    WriteLn('Normalized V50 voice written to ', ExpandFileName(AOutputFile));
    WriteLn('Changed parameter values: ', Report.Count);
    for I := 0 to Report.Count - 1 do WriteLn('  ', Report[I]);
  finally
    Report.Free; Voice.Free; OutStream.Free; S.Free;
  end;
end;

procedure RepairChecksumsFile(const AInputFile, AOutputFile: string);
var
  Input, Output: TMemoryStream;
  Report: TStringList;
  I: Integer;
begin
  if SameText(ExpandFileName(AInputFile), ExpandFileName(AOutputFile)) then
    raise Exception.Create('Input and output paths must be different');
  Input := TMemoryStream.Create; Output := TMemoryStream.Create;
  Report := TStringList.Create;
  try
    Input.LoadFromFile(AInputFile);
    if not RepairYamaha4OPChecksums(Input, Output, Report) then
    begin
      for I := 0 to Report.Count - 1 do WriteLn(Report[I]);
      raise Exception.Create('Checksum repair refused; no output file written');
    end;
    Output.SaveToFile(AOutputFile);
    WriteLn('Checksum-repaired copy written to ', ExpandFileName(AOutputFile));
    for I := 0 to Report.Count - 1 do WriteLn('  ', Report[I]);
    if Report.Count = 0 then WriteLn('No checksum changes were needed.');
  finally
    Report.Free; Output.Free; Input.Free;
  end;
end;

procedure ImportTXFile(const AInputFile, AOutputDir: string; AModel: TYamaha4OPModel);
var
  Report: TStringList;
  FormatName: string;
  Count: Integer;
begin
  Report := TStringList.Create;
  try
    Count := ImportTXConvertFile(AInputFile, AOutputDir, AModel, FormatName, Report);
    WriteLn('Imported format: ', FormatName);
    WriteLn('Voices written: ', Count);
    WriteLn('Output directory: ', ExpandFileName(AOutputDir));
  finally
    Report.Free;
  end;
end;

function ModelToTXconvert(AModel: TYamaha4OPModel): string;
begin
  case AModel of
    ymDX21: Result := 'dx21';
    ymTX81Z: Result := 'tx81z';
    ymDX11: Result := 'dx11';
    ymV50: Result := 'v50';
  else
    Result := 'tx81z';
  end;
end;

function FindNativeFB01Converter: string;
var ExeDir, Candidate, Suffix: string;
begin
  Result := '';
  ExeDir := ExtractFileDir(ExpandFileName(ParamStr(0)));
  {$IFDEF Windows}
  Suffix := '.exe';
  {$ELSE}
  Suffix := '';
  {$ENDIF}
  Candidate := IncludeTrailingPathDelimiter(ExeDir) + 'fb01_converter' + Suffix;
  if FileExists(Candidate) then Exit(Candidate);
  Candidate := ExpandFileName(IncludeTrailingPathDelimiter(ExeDir) +
    '..' + DirectorySeparator + 'bin' + DirectorySeparator + 'fb01_converter' + Suffix);
  if FileExists(Candidate) then Exit(Candidate);
  Candidate := ExpandFileName(IncludeTrailingPathDelimiter(ExeDir) +
    '..' + DirectorySeparator + 'tools' + DirectorySeparator +
    'FB01_Converter_Pascal' + DirectorySeparator + 'fb01_converter' + Suffix);
  if FileExists(Candidate) then Exit(Candidate);
end;

procedure ImportViaNativeFB01Converter(const AInputFile, AOutputDir: string;
  AModel: TYamaha4OPModel);
var
  ConverterExe, OutputFile, Ext: string;
  P: TProcess;
  Existing, Outputs: TStringList;
begin
  if not FileExists(AInputFile) then
    raise Exception.Create('Input file not found: ' + AInputFile);
  Ext := LowerCase(ExtractFileExt(AInputFile));
  if not ((Ext = '.tfi') or (Ext = '.vgi')) then
    raise Exception.Create('The native FB-01 import path currently accepts TFI and VGI files. Use --import-tx for the other native Pascal import formats.');
  if not ForceDirectories(AOutputDir) then
    if not DirectoryExists(AOutputDir) then
      raise Exception.Create('Unable to create output directory: ' + AOutputDir);

  Existing := TStringList.Create;
  Outputs := TStringList.Create;
  try
    FindFilesRecursive(AOutputDir, '*.syx', Existing);
    if Existing.Count > 0 then
      raise Exception.Create('Output directory already contains .syx files; use an empty directory');

    ConverterExe := FindNativeFB01Converter;
    if ConverterExe = '' then
      raise Exception.Create('Native fb01_converter executable not found beside MDX4OP_CLI or in bin/. Build tools/FB01_Converter_Pascal/fb01_converter.lpr first.');

    OutputFile := IncludeTrailingPathDelimiter(AOutputDir) + 'converted.syx';
    P := TProcess.Create(nil);
    try
      P.Executable := ConverterExe;
      P.Parameters.Add('--to-4op');
      P.Parameters.Add(ExpandFileName(AInputFile));
      P.Parameters.Add(OutputFile);
      P.Parameters.Add(ModelToTXconvert(AModel));
      P.Options := [poWaitOnExit];
      P.Execute;
      if P.ExitStatus <> 0 then
        raise Exception.CreateFmt('Native FB-01 converter returned exit code %d', [P.ExitStatus]);
    finally
      P.Free;
    end;

    FindFilesRecursive(AOutputDir, '*.syx', Outputs);
    if Outputs.Count = 0 then
      raise Exception.Create('Native FB-01 converter completed but produced no .syx output');
    WriteLn('Native Pascal TFI/VGI import completed.');
    WriteLn('Source: ', ExpandFileName(AInputFile));
    WriteLn('Target model: ', ModelToTXconvert(AModel));
    WriteLn('Voice SysEx files: ', Outputs.Count);
    WriteLn('Output directory: ', ExpandFileName(AOutputDir));
  finally
    Outputs.Free;
    Existing.Free;
  end;
end;

procedure Run;
var
  Files: TStringList;
  I: Integer;
  Command: string;
  Model: TYamaha4OPModel;
  Level: Integer;
begin
  if ParamCount = 0 then begin Help; Halt(2); end;
  Command := ParamStr(1);
  if (Command = '--help') or (Command = '-h') then
  begin
    Help;
    Exit;
  end;
  if ((Command = '--info') or (Command = '--scan-sysex') or
      (Command = '--yamaha4op') or (Command = '--validate-v50')) and
      (ParamCount = 2) then
  begin
    AnalyzeFile(ParamStr(2), Command = '--yamaha4op',
      Command = '--validate-v50');
    Exit;
  end;
  if (Command = '--voices') and (ParamCount = 2) then
  begin ListVoices(ParamStr(2)); Exit; end;

  if (Command = '--import-tx') and (ParamCount >= 3) and (ParamCount <= 4) then
  begin
    Model := ymTX81Z;
    if (ParamCount = 4) and not ParseModel(ParamStr(4), Model) then
      raise Exception.Create('Unknown model: ' + ParamStr(4));
    ImportTXFile(ParamStr(2), ParamStr(3), Model);
    Exit;
  end;

  if ((Command = '--import-txconvert') or (Command = '--import-fb01')) and
     (ParamCount >= 3) and (ParamCount <= 4) then
  begin
    Model := ymTX81Z;
    if (ParamCount = 4) and not ParseModel(ParamStr(4), Model) then
      raise Exception.Create('Unknown model: ' + ParamStr(4));
    ImportViaNativeFB01Converter(ParamStr(2), ParamStr(3), Model);
    Exit;
  end;

  if (Command = '--hash') and (ParamCount >= 2) and (ParamCount <= 3) then
  begin
    Level := 3;
    if ParamCount = 3 then Level := StrToIntDef(ParamStr(3), 3);
    HashVoice(ParamStr(2), Level);
    Exit;
  end;

  if (Command = '--repair-checksums') and (ParamCount = 3) then
  begin
    RepairChecksumsFile(ParamStr(2), ParamStr(3));
    Exit;
  end;

  if (Command = '--normalize-v50') and (ParamCount = 3) then
  begin
    NormalizeV50File(ParamStr(2), ParamStr(3));
    Exit;
  end;

  if (Command = '--compare') and (ParamCount >= 3) and (ParamCount <= 4) then
  begin
    Level := 3;
    if ParamCount = 4 then Level := StrToIntDef(ParamStr(4), 3);
    CompareVoiceFiles(ParamStr(2), ParamStr(3), Level);
    Exit;
  end;

  if (Command = '--dupes') and (ParamCount >= 2) and (ParamCount <= 3) then
  begin
    Level := 3;
    if ParamCount = 3 then Level := StrToIntDef(ParamStr(3), 3);
    FindDuplicateVoices(ParamStr(2), Level);
    Exit;
  end;

  if (Command = '--split') and (ParamCount >= 3) and (ParamCount <= 4) then
  begin
    Model := ymV50;
    if (ParamCount = 4) and not ParseModel(ParamStr(4), Model) then
      raise Exception.Create('Unknown model: ' + ParamStr(4));
    SplitBank(ParamStr(2), ParamStr(3), Model);
    Exit;
  end;

  if (Command = '--join') and (ParamCount >= 3) and (ParamCount <= 4) then
  begin
    Model := ymV50;
    if (ParamCount = 4) and not ParseModel(ParamStr(4), Model) then
      raise Exception.Create('Unknown model: ' + ParamStr(4));
    JoinVoices(ParamStr(2), ParamStr(3), Model);
    Exit;
  end;

  if (Command = '--batch') and (ParamCount = 2) then
  begin
    if not DirectoryExists(ParamStr(2)) then
      raise Exception.Create('Directory not found: ' + ParamStr(2));
    Files := TStringList.Create;
    try
      FindFilesRecursive(ParamStr(2), '*.syx', Files);
      FindFilesRecursive(ParamStr(2), '*.mid', Files);
      FindFilesRecursive(ParamStr(2), '*.midi', Files);
      WriteLn('Files found: ', Files.Count);
      for I := 0 to Files.Count - 1 do
      begin
        WriteLn;
        AnalyzeFile(Files[I], False, False);
      end;
    finally
      Files.Free;
    end;
    Exit;
  end;
  Help;
  Halt(2);
end;

begin
  try
    Run;
  except
    on E: Exception do
    begin
      WriteLn(StdErr, E.ClassName, ': ', E.Message);
      Halt(1);
    end;
  end;
end.
