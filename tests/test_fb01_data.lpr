program test_fb01_data;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untFB01Data;

var
  Voices, Loaded: TFB01VoiceArray;
  S: TMemoryStream;
  Err: string;
  I, J: Integer;
begin
  SetLength(Voices, FB01_BANK_VOICES);
  for I := 0 to High(Voices) do
    for J := 0 to FB01_VOICE_SIZE - 1 do
      Voices[I].Data[J] := (I * 7 + J) and $FF;
  S := TMemoryStream.Create;
  try
    if not FB01WriteRawStream(S, Voices, Err) then
      raise Exception.Create(Err);
    if S.Size <> FB01_BANK_SIZE then
      raise Exception.Create('Incorrect raw bank byte count');
    S.Position := 0;
    if not FB01ReadRawStream(S, Loaded, Err) then
      raise Exception.Create(Err);
    if Length(Loaded) <> FB01_BANK_VOICES then
      raise Exception.Create('Incorrect voice count');
    for I := 0 to High(Voices) do
      if not CompareMem(@Voices[I].Data[0], @Loaded[I].Data[0], FB01_VOICE_SIZE) then
        raise Exception.CreateFmt('Round-trip mismatch at voice %d', [I]);
    S.Size := 63;
    if FB01ReadRawStream(S, Loaded, Err) then
      raise Exception.Create('Truncated raw data was unexpectedly accepted');
    if Pos('complete 64-byte voices', Err) = 0 then
      raise Exception.Create('Truncation diagnostic missing');
  finally
    S.Free;
  end;
  WriteLn('FB-01 raw voice/bank tests passed');
end.
