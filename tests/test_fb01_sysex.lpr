program test_fb01_sysex;
{$mode ObjFPC}{$H+}
uses Classes, SysUtils, untFB01Data, untFB01SysEx;
var V, Loaded: TFB01VoiceArray; S: TMemoryStream; Infos: TFB01DumpInfos;
  Err: string; I, J: Integer;
begin
  SetLength(V, 1);
  for I := 0 to 63 do V[0].Data[I] := (I * 19 + 7) and $FF;
  S := TMemoryStream.Create;
  try
    if not FB01WriteVoiceSysEx(V[0], 0, 0, S, Err) then raise Exception.Create(Err);
    if S.Size <> 139 then raise Exception.CreateFmt('Unexpected single voice SysEx length %d',[S.Size]);
    S.Position := 0;
    if not FB01ParseSysEx(S, Loaded, Infos, Err) then raise Exception.Create(Err);
    if (Length(Loaded) <> 1) or (Length(Infos) <> 1) or not Infos[0].ChecksumValid then
      raise Exception.Create('Single voice SysEx parse result incorrect');
    if not CompareMem(@V[0].Data[0], @Loaded[0].Data[0], 64) then
      raise Exception.Create('Single voice SysEx round trip mismatch');
    // A valid payload without the mandatory F7 terminator must not be accepted.
    S.Size := S.Size - 1;
    S.Position := 0;
    if FB01ParseSysEx(S, Loaded, Infos, Err) then
      raise Exception.Create('Unterminated single-voice SysEx was accepted');
    if Length(Loaded) <> 0 then
      raise Exception.Create('Voice data from an unterminated frame was retained');
    SetLength(V, 48);
    for I := 0 to 47 do for J := 0 to 63 do V[I].Data[J] := (I * 11 + J * 7) and $FF;
    if not FB01WriteBank0SysEx(V, 3, S, Err) then raise Exception.Create(Err);
    if S.Size <> 6363 then raise Exception.CreateFmt('Unexpected bank SysEx length %d',[S.Size]);
    S.Position := 0;
    if not FB01ParseSysEx(S, Loaded, Infos, Err) then raise Exception.Create(Err);
    if (Length(Loaded) <> 48) or (Length(Infos) <> 1) or not Infos[0].ChecksumValid then
      raise Exception.Create('Bank SysEx parse result incorrect');
    for I := 0 to 47 do
      if not CompareMem(@V[I].Data[0], @Loaded[I].Data[0], 64) then
        raise Exception.CreateFmt('Bank voice %d round trip mismatch',[I]);
    // Corrupt a nibble in the first data block; checksum validation must reject it.
    S.Position := 9; S.WriteByte($01); S.Position := 0;
    if FB01ParseSysEx(S, Loaded, Infos, Err) then
      raise Exception.Create('Corrupt bank checksum was accepted');
  finally S.Free end;
  WriteLn('FB-01 SysEx tests passed');
end.
