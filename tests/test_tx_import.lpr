program test_tx_import;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untTXImport, untYamaha4OPProfiles;

var
  Data: TBytes;
  S, O: TFileStream;
  Report: TStringList;
  I, J, Count: Integer;
  Fmt, Root, InputName, OutputDir, VoiceFile: string;
  B: Byte;
begin
  Root := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'mdx-tx-import-test';
  OutputDir := IncludeTrailingPathDelimiter(Root) + 'out';
  InputName := IncludeTrailingPathDelimiter(Root) + 'sample.txz';
  ForceDirectories(Root);
  if DirectoryExists(OutputDir) then
    DeleteFile(IncludeTrailingPathDelimiter(OutputDir) + 'import-manifest.txt');

  SetLength(Data, 6538);
  FillChar(Data[0], Length(Data), 0);
  for I := 0 to 31 do
  begin
    for J := 0 to 127 do
      Data[I * 128 + J] := (I + J) and $7F;
    Move('TESTVOICE ', Data[I * 128 + 57], 10);
  end;

  S := TFileStream.Create(InputName, fmCreate);
  try
    S.WriteBuffer(Data[0], Length(Data));
  finally
    S.Free;
  end;

  Report := TStringList.Create;
  try
    Count := ImportTXConvertFile(InputName, OutputDir, ymTX81Z, Fmt, Report);
    if Count <> 32 then raise Exception.CreateFmt('Expected 32 voices, got %d', [Count]);
    if Fmt <> 'X-OR TX81Z bank' then raise Exception.Create('Unexpected format: ' + Fmt);
    if not FileExists(IncludeTrailingPathDelimiter(OutputDir) + 'import-manifest.txt') then
      raise Exception.Create('Manifest was not written');
    VoiceFile := IncludeTrailingPathDelimiter(OutputDir) + '001_TESTVOICE_.syx';
    if not FileExists(VoiceFile) then
    begin
      VoiceFile := IncludeTrailingPathDelimiter(OutputDir) + '001_TESTVOICE.syx';
      if not FileExists(VoiceFile) then
        raise Exception.Create('First voice SysEx output was not written');
    end;
    O := TFileStream.Create(VoiceFile, fmOpenRead or fmShareDenyNone);
    try
      if O.Size < 10 then raise Exception.Create('SysEx output is unexpectedly short');
      O.ReadBuffer(B, 1);
      if B <> $F0 then raise Exception.Create('Output does not start with F0');
    finally
      O.Free;
    end;
  finally
    Report.Free;
  end;
  { SoundDiver stores a 50-byte VMM prefix, a variable-length name,
    then a 33-byte VMM tail. }
  SetLength(Data, 200);
  FillChar(Data[0], Length(Data), 0);
  Data[0] := Ord('M'); Data[1] := Ord('R'); Data[2] := Ord('O'); Data[3] := Ord('F');
  Data[20] := Ord('T'); Data[21] := Ord('N'); Data[22] := Ord('E'); Data[23] := Ord('L');
  Data[41] := 4;
  Move('TEST', Data[42], 4);
  for I := 0 to 49 do Data[54 + I] := I and $7F;
  for I := 0 to 32 do Data[111 + I] := (I + 50) and $7F;
  InputName := IncludeTrailingPathDelimiter(Root) + 'sounddiver.lib';
  S := TFileStream.Create(InputName, fmCreate);
  try S.WriteBuffer(Data[0], Length(Data)); finally S.Free; end;
  Count := ImportTXConvertFile(InputName, OutputDir, ymTX81Z, Fmt, Report);
  if (Count <> 1) or (Fmt <> 'Emagic SoundDiver TX81Z library') then
    raise Exception.Create('SoundDiver adapter regression failed');

  { Opcode Galaxy has a fixed 32-voice 84-byte compact bank layout. }
  SetLength(Data, 4876);
  FillChar(Data[0], Length(Data), 0);
  Move('Yamaha TX81Z', Data[$1D], 12);
  for I := 0 to 31 do
    for J := 0 to 83 do
      Data[$07B3 + I * 84 + J] := (I + J) and $7F;
  InputName := IncludeTrailingPathDelimiter(Root) + 'galaxy.lib';
  S := TFileStream.Create(InputName, fmCreate);
  try S.WriteBuffer(Data[0], Length(Data)); finally S.Free; end;
  Count := ImportTXConvertFile(InputName, OutputDir, ymTX81Z, Fmt, Report);
  if (Count <> 32) or (Fmt <> 'Opcode Galaxy TX81Z library') then
    raise Exception.Create('Opcode Galaxy adapter regression failed');

  { PAT archives contain one ACED/VCED pair per 129-byte record. }
  SetLength(Data, 140);
  FillChar(Data[0], Length(Data), 0);
  Data[0] := 0;
  Move('LM  8976AE', Data[1], 10);
  Move('PATVOICE  ', Data[11 + 35 + 77], 10);
  InputName := IncludeTrailingPathDelimiter(Root) + 'test.pat';
  S := TFileStream.Create(InputName, fmCreate);
  try S.WriteBuffer(Data[0], Length(Data)); finally S.Free; end;
  Count := ImportTXConvertFile(InputName, OutputDir, ymTX81Z, Fmt, Report);
  if (Count <> 1) or
     (Fmt <> 'Bowker/Henderson/Michelson TX81Z/DX11 PAT archive') then
    raise Exception.Create('PAT adapter regression failed');

  { V50 YS S/V disk image: four 25-voice banks at fixed offsets. }
  SetLength(Data, 32768);
  FillChar(Data[0], Length(Data), 0);
  Move('YS S/V', Data[4], 6);
  for I := 0 to 3 do
    for J := 0 to 24 do
      Data[$1000 + $2000 * I + 128 * J + 57] := Ord('V');
  InputName := IncludeTrailingPathDelimiter(Root) + 'v50.img';
  S := TFileStream.Create(InputName, fmCreate);
  try S.WriteBuffer(Data[0], Length(Data)); finally S.Free; end;
  Count := ImportTXConvertFile(InputName, OutputDir, ymV50, Fmt, Report);
  if (Count <> 100) or (Fmt <> 'Yamaha V50 YS S/V disk image') then
    raise Exception.Create('V50 YS S/V disk adapter regression failed');

  WriteLn('TX import regression passed: TX81Z, PAT, SoundDiver, Opcode Galaxy and V50 disk');
end.
