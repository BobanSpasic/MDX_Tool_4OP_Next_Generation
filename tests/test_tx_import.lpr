program test_tx_import;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untTXImport, untYamaha4OPProfiles;

var
  Data: array[0..6537] of Byte;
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

  FillChar(Data, SizeOf(Data), 0);
  for I := 0 to 31 do
  begin
    for J := 0 to 127 do
      Data[I * 128 + J] := (I + J) and $7F;
    Move('TESTVOICE ', Data[I * 128 + 57], 10);
  end;

  S := TFileStream.Create(InputName, fmCreate);
  try
    S.WriteBuffer(Data, SizeOf(Data));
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
  WriteLn('TX import regression passed: ', Count, ' voices; ', Fmt);
end.
