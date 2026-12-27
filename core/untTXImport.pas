unit untTXImport;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils, unt4OPVoice, untYamaha4OPProfiles;

type
  TTXImportedVoice = array[0..127] of Byte;
  TTXImportedVoices = array of TTXImportedVoice;

function ImportTXConvertFile(const AInputFile, AOutputDir: string;
  AModel: TYamaha4OPModel; out AFormat: string;
  AReport: TStrings): Integer;

implementation

function BytesMatch(const AData: TBytes; AOffset: SizeInt;
  const AText: AnsiString): Boolean;
var I: Integer;
begin
  Result := False;
  if (AOffset < 0) or (AOffset + Length(AText) > Length(AData)) then Exit;
  for I := 1 to Length(AText) do
    if AData[AOffset + I - 1] <> Ord(AText[I]) then Exit;
  Result := True;
end;

function FindBytes(const AData: TBytes; const AText: AnsiString;
  AStart: SizeInt): SizeInt;
var I: SizeInt;
begin
  Result := -1;
  if Length(AText) = 0 then Exit;
  if AStart < 0 then AStart := 0;
  for I := AStart to Length(AData) - Length(AText) do
    if BytesMatch(AData, I, AText) then Exit(I);
end;

procedure GetDefaultVMEM(out AVoice: TTXImportedVoice);
var V: T4OPVoiceContainer; S: TMemoryStream;
begin
  V := T4OPVoiceContainer.Create;
  S := TMemoryStream.Create;
  try
    V.InitVoice;
    V.Save_VMEM_ToStream(S);
    if S.Size <> 128 then
      raise EReadError.Create('Internal error: default VMEM is not 128 bytes');
    S.Position := 0;
    S.ReadBuffer(AVoice[0], 128);
  finally
    S.Free;
    V.Free;
  end;
end;

procedure AddVoice(var AVoices: TTXImportedVoices; const AData: TBytes;
  AOffset, ALength: SizeInt);
var N: SizeInt;
begin
  if (AOffset < 0) or (ALength <= 0) or (ALength > 128) or
     (AOffset + ALength > Length(AData)) then
    raise EReadError.CreateFmt('Voice record outside file bounds (offset=%d length=%d)',
      [AOffset, ALength]);
  N := Length(AVoices);
  SetLength(AVoices, N + 1);
  GetDefaultVMEM(AVoices[N]);
  Move(AData[AOffset], AVoices[N][0], ALength);
end;

procedure AddRecords(var AVoices: TTXImportedVoices; const AData: TBytes;
  AOffset, AStride, ACount, ARecordLength: SizeInt);
var I: SizeInt;
begin
  if (ACount <= 0) or (AStride < ARecordLength) then
    raise EReadError.Create('Invalid source record geometry');
  for I := 0 to ACount - 1 do
    AddVoice(AVoices, AData, AOffset + I * AStride, ARecordLength);
end;

function SafeStem(const S: string): string;
var I: Integer;
begin
  Result := Trim(S);
  for I := 1 to Length(Result) do
    if not (Result[I] in ['A'..'Z','a'..'z','0'..'9','-','_']) then
      Result[I] := '_';
  if Result = '' then Result := 'VOICE';
end;

procedure AddSoundDiverVoice(var AVoices: TTXImportedVoices;
  const AData: TBytes; ARecordOffset, ANameLength: SizeInt);
var
  V: TTXImportedVoice;
  N: SizeInt;
begin
  if (ANameLength < 0) or (ANameLength > 10) or
     (ARecordOffset + ANameLength + 30 + 50 > Length(AData)) or
     (ARecordOffset + ANameLength + 30 + 90 > Length(AData)) or
     (ARecordOffset + 22 + ANameLength > Length(AData)) then
    raise EReadError.Create('Truncated SoundDiver TX81Z voice record');
  GetDefaultVMEM(V);
  Move(AData[ARecordOffset + ANameLength + 30], V[0], 50);
  if ANameLength > 0 then
    Move(AData[ARecordOffset + 22], V[57], ANameLength);
  if ANameLength < 10 then
    FillChar(V[57 + ANameLength], 10 - ANameLength, $20);
  Move(AData[ARecordOffset + ANameLength + 87], V[67], 33);
  N := Length(AVoices);
  SetLength(AVoices, N + 1);
  AVoices[N] := V;
end;

procedure AddCompactVoice(var AVoices: TTXImportedVoices;
  const AData: TBytes; AOffset, ALength: SizeInt);
var N: SizeInt;
begin
  if (AOffset < 0) or (ALength <= 0) or (ALength > 128) or
     (AOffset + ALength > Length(AData)) then
    raise EReadError.Create('Compact voice record outside file bounds');
  N := Length(AVoices);
  SetLength(AVoices, N + 1);
  GetDefaultVMEM(AVoices[N]);
  Move(AData[AOffset], AVoices[N][0], ALength);
end;

procedure AddV50DiskVoice(var AVoices: TTXImportedVoices;
  const AData: TBytes; AOffset: SizeInt);
var N: SizeInt; V: TTXImportedVoice;
begin
  if (AOffset < 0) or (AOffset + 128 > Length(AData)) then
    raise EReadError.Create('Truncated V50 disk voice record');
  Move(AData[AOffset], V[0], 128);
  if V[86] < 50 then Inc(V[86], 51)
  else Dec(V[86], 50);
  N := Length(AVoices);
  SetLength(AVoices, N + 1);
  AVoices[N] := V;
end;

procedure AddPATVoice(var AVoices: TTXImportedVoices;
  const AData: TBytes; ARecordOffset: SizeInt);
var
  S, Raw: TMemoryStream;
  V: T4OPVoiceContainer;
  N: SizeInt;
begin
  if ARecordOffset + 129 > Length(AData) then
    raise EReadError.Create('Truncated Bowker/Henderson/Michelson PAT record');
  S := TMemoryStream.Create;
  Raw := TMemoryStream.Create;
  V := T4OPVoiceContainer.Create;
  try
    S.WriteBuffer(AData[ARecordOffset], 129);
    if not V.Load_VCED_FromStream(S, 35) then
      raise EReadError.Create('Unable to decode PAT VCED section');
    if not V.Load_ACED_FromStream(S, 1) then
      raise EReadError.Create('Unable to decode PAT ACED section');
    if not V.Save_VMEM_ToStream(Raw) or (Raw.Size <> 128) then
      raise EWriteError.Create('Unable to convert PAT voice to VMEM');
    N := Length(AVoices);
    SetLength(AVoices, N + 1);
    Raw.Position := 0;
    Raw.ReadBuffer(AVoices[N][0], 128);
  finally
    V.Free;
    Raw.Free;
    S.Free;
  end;
end;

function ImportTXConvertFile(const AInputFile, AOutputDir: string;
  AModel: TYamaha4OPModel; out AFormat: string;
  AReport: TStrings): Integer;
var
  Data: TBytes;
  Voices: TTXImportedVoices;
  Ext: string;
  S: TFileStream;
  I, J, P, Count: SizeInt;
  ExtNumber: Integer;
  Voice: T4OPVoiceContainer;
  Raw, OutStream: TMemoryStream;
  Policy: TYamaha4OPExtensionPolicy;
  Name, OutName: string;
  Manifest: TStringList;
  Marker: SizeInt;
begin
  Result := 0;
  AFormat := '';
  SetLength(Voices, 0);
  if not FileExists(AInputFile) then
    raise EFOpenError.Create('Input file not found: ' + AInputFile);
  S := TFileStream.Create(AInputFile, fmOpenRead or fmShareDenyNone);
  try
    if S.Size > 64 * 1024 * 1024 then
      raise EReadError.Create('Input exceeds the 64 MiB safety limit');
    SetLength(Data, S.Size);
    if S.Size > 0 then S.ReadBuffer(Data[0], S.Size);
  finally
    S.Free;
  end;
  Ext := LowerCase(ExtractFileExt(AInputFile));

  { Exact-layout source formats that already contain Yamaha 4OP VMM records.
    Parameter-converting formats (TFI/VGI, VOPM, FB-01, PAT, etc.) are
    intentionally handled by dedicated adapters/tools, never guessed here. }

  if (Ext = '.txz') and (Length(Data) = 6538) then
  begin
    AFormat := 'X-OR TX81Z bank';
    AddRecords(Voices, Data, 0, 128, 32, 128);
  end
  else if (Ext = '.b15') and (Length(Data) = 10755) and
          BytesMatch(Data, 6, 'YAMAHA TX81Z') then
  begin
    AFormat := 'Voyetra SIDEMAN/PATCHMASTER TX81Z bank';
    AddRecords(Voices, Data, $060F, 128, 32, 128);
  end
  else if (Ext = '.v5b') and (Length(Data) = 24576) then
  begin
    AFormat := 'X-OR V50 bank';
    AddRecords(Voices, Data, 0, 128, 100, 128);
  end
  else if (Ext = '.vlb') and (Length(Data) >= 4848 + 100 * 128) and
          BytesMatch(Data, 0, 'YSVLYSVLYSVLYSVL') then
  begin
    AFormat := 'Musicode V50 Voice Development System library';
    AddRecords(Voices, Data, 4848, 128, 100, 128);
  end
  else if (Ext = '.b15') and (Length(Data) = 4097) and (Data[0] = $DD) then
  begin
    AFormat := 'Tim Thompson Glib raw 4OP bank';
    AddRecords(Voices, Data, 1, 128, 32, 128);
  end
  else if (Ext = '.dx1') and (Length(Data) = 4097) and (Data[0] = $DD) then
  begin
    AFormat := 'Tim Thompson Glib raw 4OP bank';
    AddRecords(Voices, Data, 1, 128, 32, 128);
  end
  else if (Ext = '.tx8') and (Length(Data) >= 54) and
          BytesMatch(Data, 0, 'TX81Z') and
          ((Length(Data) - 9) div 173 > 0) then
  begin
    Count := (Length(Data) - 9) div 173;
    if 54 + (Count - 1) * 173 + 128 > Length(Data) then
      raise EReadError.Create('Truncated M. Gregory TX81Z Programmer file');
    AFormat := 'M. Gregory TX81Z Programmer';
    AddRecords(Voices, Data, 54, 173, Count, 128);
  end
  else if (Ext = '.d21') and (Length(Data) = 2375) then
  begin
    AFormat := 'CX5M YRM305 DX21 bank';
    AddRecords(Voices, Data, 39, 73, 32, 73);
  end
  else if (Length(Data) = 32768) and BytesMatch(Data, 4, 'YS S/V') then
  begin
    AFormat := 'Yamaha V50 YS S/V disk image';
    for I := 0 to 3 do
      for J := 0 to 24 do
        AddV50DiskVoice(Voices, Data, $1000 + $2000 * I + 128 * J);
  end
  else if (Length(Data) = 32768) and BytesMatch(Data, 4, 'V50SYN') then
  begin
    AFormat := 'Yamaha V50 SYN disk image';
    for I := 0 to 3 do
      for J := 0 to 24 do
        AddV50DiskVoice(Voices, Data, $3900 + $0C80 * I + 128 * J);
  end
  else if ((Copy(Ext, 1, 2) = '.i') or (Copy(Ext, 1, 2) = '.v')) and
          TryStrToInt(Copy(Ext, 3, Length(Ext) - 2), ExtNumber) and
          ((Length(Data) = 17729) or (Length(Data) = 26624) or
           (Length(Data) > 50000)) then
  begin
    AFormat := 'Yamaha V50 internal disk file';
    Count := (Length(Data) - $3600) div 128;
    if Count > 100 then Count := 100;
    for I := 0 to Count - 1 do
      AddV50DiskVoice(Voices, Data, $3600 + 128 * I);
  end
  else if (Ext = '.sql') and BytesMatch(Data, 0, 'LIST') and
          BytesMatch(Data, $20, 'Yamaha TX81Z') then
  begin
    AFormat := 'MidiQuest TX81Z SQL library';
    P := 0;
    while True do
    begin
      Marker := FindBytes(Data, 'ccc222', P);
      if Marker < 0 then Break;
      if Marker >= 67 then
        if Marker - 67 + 128 <= Length(Data) then
          AddVoice(Voices, Data, Marker - 67, 128);
      P := Marker + 6;
    end;
  end
  else if (Ext = '.pat') and BytesMatch(Data, 0,
          #$00 + 'LM  8976AE') then
  begin
    AFormat := 'Bowker/Henderson/Michelson TX81Z/DX11 PAT archive';
    if ((Length(Data) - 11) mod 129) <> 0 then
      raise EReadError.Create('PAT file has an incomplete 129-byte voice record');
    Count := (Length(Data) - 11) div 129;
    for I := 0 to Count - 1 do
      AddPATVoice(Voices, Data, 11 + I * 129);
  end
  else if (Ext = '.lib') and BytesMatch(Data, 0, 'MROF') then
  begin
    AFormat := 'Emagic SoundDiver TX81Z library';
    P := 0;
    while True do
    begin
      Marker := FindBytes(Data, 'TNEL', P);
      if Marker < 0 then Break;
      if Marker + 22 > Length(Data) then
        raise EReadError.Create('Truncated SoundDiver voice header');
      Count := Data[Marker + 21];
      AddSoundDiverVoice(Voices, Data, Marker, Count);
      P := Marker + Count + 30 + 90;
    end;
  end
  else if (Ext = '.lib') and (Length(Data) = 4876) and
          BytesMatch(Data, $1D, 'Yamaha TX81Z') then
  begin
    AFormat := 'Opcode Galaxy TX81Z library';
    AddRecords(Voices, Data, $07B3, 84, 32, 84);
  end
  else if BytesMatch(Data, $1C, 'TX81Z Voice') then
  begin
    AFormat := 'Opcode Galaxy TX81Z voice collection';
    Count := (Length(Data) - 66) div 84;
    if (Count <= 0) or ($42 + Count * 84 > Length(Data)) then
      raise EReadError.Create('Invalid Opcode Galaxy TX81Z voice collection');
    AddRecords(Voices, Data, $42, 84, Count, 84);
  end
  else if (Length(Data) > $F6) and
          BytesMatch(Data, $48, 'ccc222') and
          BytesMatch(Data, $9C, 'ccc222') and
          BytesMatch(Data, $F0, 'ccc222') then
  begin
    AFormat := 'Opcode Galaxy TX81Z compact voice bank';
    Count := (Length(Data) - 5) div 84;
    if Count > 0 then AddRecords(Voices, Data, 5, 84, Count, 84);
  end
  else if (Ext = '.vmm') or (Ext = '.bin') then
  begin
    if (Length(Data) > 0) and ((Length(Data) mod 128) = 0) then
    begin
      AFormat := 'Headerless Yamaha 4OP VMM records';
      AddRecords(Voices, Data, 0, 128, Length(Data) div 128, 128);
    end;
  end;

  if Length(Voices) = 0 then
  begin
    if AFormat = '' then
      raise EReadError.Create('No implemented TXconvert-compatible 4OP import adapter matched this file. The source was not modified.');
    raise EReadError.Create('Recognized ' + AFormat + ' but no complete voice records were found.');
  end;

  if not ForceDirectories(AOutputDir) then
    if not DirectoryExists(AOutputDir) then
      raise EWriteError.Create('Unable to create output directory: ' + AOutputDir);

  Voice := T4OPVoiceContainer.Create;
  Raw := TMemoryStream.Create;
  OutStream := TMemoryStream.Create;
  Manifest := TStringList.Create;
  try
    Policy := GetExtensionPolicy(AModel);
    Manifest.Add('Format=' + AFormat);
    Manifest.Add('Source=' + ExpandFileName(AInputFile));
    Manifest.Add('ImportedVoices=' + IntToStr(Length(Voices)));
    Manifest.Add('VoiceIndex=Filename=VoiceName');
    for I := 0 to High(Voices) do
    begin
      Raw.Clear;
      Raw.WriteBuffer(Voices[I][0], 128);
      Raw.Position := 0;
      Voice.InitVoice;
      if not Voice.Load_VMEM_FromStream(Raw, 0) then
        raise EReadError.CreateFmt('Unable to decode imported voice %d', [I + 1]);
      Voice.Model := AModel;
      Voice.HasACED := Policy.HasACED;
      Voice.HasACED2 := Policy.HasACED2;
      Voice.HasACED3 := Policy.HasACED3;
      Voice.HasDELAY := False;
      Voice.HasEFEDS := False;
      Name := SafeStem(Voice.GetVoiceName);
      OutName := IncludeTrailingPathDelimiter(AOutputDir) +
        Format('%.3d_%s.syx', [I + 1, Name]);
      OutStream.Clear;
      Voice.SysExVoiceToStream(1, OutStream);
      OutStream.SaveToFile(OutName);
      Manifest.Add(Format('%.3d=%s=%s', [I + 1, ExtractFileName(OutName),
        Trim(Voice.GetVoiceName)]));
    end;
    Manifest.SaveToFile(IncludeTrailingPathDelimiter(AOutputDir) + 'import-manifest.txt');
  finally
    Manifest.Free;
    OutStream.Free;
    Raw.Free;
    Voice.Free;
  end;
  Result := Length(Voices);
  if Assigned(AReport) then
  begin
    AReport.Add('Format=' + AFormat);
    AReport.Add('ImportedVoices=' + IntToStr(Result));
    AReport.Add('OutputDirectory=' + ExpandFileName(AOutputDir));
  end;
end;

end.
