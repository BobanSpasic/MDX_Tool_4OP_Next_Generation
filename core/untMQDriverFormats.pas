unit untMQDriverFormats;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

procedure InspectMQTMGLBL(AStream: TStream; ADest: TStrings);
procedure InspectSysXDesc(AStream: TStream; ADest: TStrings);
var
  Frames: TSysExFrames;
  P, FormEnd, DataEnd: Int64;
  FormSize, DataSize: LongWord;
  FormType, ChunkID: AnsiString;
  I, ChunkCount: Integer;
begin
  ADest.Clear;
  if AStream.Size < 16 then
    raise Exception.Create('Truncated SysXDesc FORM header');
  if not ReadFourCC(AStream, 0, ChunkID) or (ChunkID <> 'FORM') then
    raise Exception.Create('Not a FORM resource');
  if not ReadBE32(AStream, 4, FormSize) or (FormSize < 8) or
     not IsRangeValid(8, FormSize, AStream.Size) then
    raise Exception.Create('Invalid SysXDesc FORM size');
  if not ReadFourCC(AStream, 8, FormType) then
    raise Exception.Create('Missing SysXDesc form type');
  // Unlike conventional four-byte IFF form types, these Sound Quest resources
  // use the eight-byte identifier "SYSXDESC" before their DATA records.
  if (FormType <> 'SYSX') then
  begin
    AStream.Position := 8;
    SetLength(FormType, 8);
    if AStream.Read(FormType[1], 8) <> 8 then
      raise Exception.Create('Truncated SysXDesc form type');
  end
  else
  begin
    AStream.Position := 8;
    SetLength(FormType, 8);
    if AStream.Read(FormType[1], 8) <> 8 then
      raise Exception.Create('Truncated SysXDesc form type');
  end;
  if FormType <> 'SYSXDESC' then
    raise Exception.CreateFmt('Unexpected FORM type: "%s"', [String(FormType)]);

  FormEnd := 8 + FormSize;
  P := 16;
  ChunkCount := 0;
  ADest.Add('Format=SysXDesc');
  ADest.Add('FileSize=' + IntToStr(AStream.Size));
  ADest.Add('FormType=' + String(FormType));
  ADest.Add('FormSize=' + IntToStr(FormSize));
  while IsRangeValid(P, 8, FormEnd) do
  begin
    if not ReadFourCC(AStream, P, ChunkID) then Break;
    if not IsPrintableFourCC(ChunkID) then Break;
    if not ReadBE32(AStream, P + 4, DataSize) then Break;
    if not IsRangeValid(P + 8, DataSize, FormEnd) then
    begin
      ADest.Add(Format('WARNING chunk at %d exceeds FORM boundary', [P]));
      Break;
    end;
    DataEnd := P + 8 + DataSize;
    ADest.Add(Format('CHUNK %d ID="%s" offset=%d size=%d',
      [ChunkCount, String(ChunkID), P, DataSize]));
    Inc(ChunkCount);
    if DataEnd <= P then Break;
    P := DataEnd;
  end;
  ADest.Add('ChunkCount=' + IntToStr(ChunkCount));
  ScanSysEx(AStream, Frames, True);
  ADest.Add('SysExFrames=' + IntToStr(Length(Frames)));
  for I := 0 to High(Frames) do
    ADest.Add(Format('SYSEX %d offset=%d length=%d terminated=%s seven_bit=%s',
      [I, Frames[I].Offset, Frames[I].Length,
       BoolToStr(Frames[I].Terminated, True),
       BoolToStr(Frames[I].SevenBitData, True)]));
end;

procedure InspectMQDriverFile(AStream: TStream; ADest: TStrings);

implementation

uses untBinaryUtils, untContainerScanner, untSysExScanner;

function ReadBE32(AStream: TStream; AOffset: Int64; out AValue: LongWord): Boolean;
var
  B: array[0..3] of Byte;
begin
  Result := False;
  AValue := 0;
  if not IsRangeValid(AOffset, 4, AStream.Size) then Exit;
  AStream.Position := AOffset;
  if AStream.Read(B, SizeOf(B)) <> SizeOf(B) then Exit;
  AValue := (LongWord(B[0]) shl 24) or (LongWord(B[1]) shl 16) or
    (LongWord(B[2]) shl 8) or LongWord(B[3]);
  Result := True;
end;

function ReadLE32(AStream: TStream; AOffset: Int64; out AValue: LongWord): Boolean;
var
  B: array[0..3] of Byte;
begin
  Result := False;
  AValue := 0;
  if not IsRangeValid(AOffset, 4, AStream.Size) then Exit;
  AStream.Position := AOffset;
  if AStream.Read(B, SizeOf(B)) <> SizeOf(B) then Exit;
  AValue := LongWord(B[0]) or (LongWord(B[1]) shl 8) or
    (LongWord(B[2]) shl 16) or (LongWord(B[3]) shl 24);
  Result := True;
end;

function IsPrintableFourCC(const S: AnsiString): Boolean;
var
  I: Integer;
begin
  Result := Length(S) = 4;
  if not Result then Exit;
  for I := 1 to 4 do
    if (Ord(S[I]) < $20) or (Ord(S[I]) > $7E) then Exit(False);
end;

procedure InspectMQTMGLBL(AStream: TStream; ADest: TStrings);
var
  HeaderSize, Version: LongWord;
  P, DataEnd, ChunkCount: Int64;
  ID: AnsiString;
  ChunkSize: LongWord;
  TailSize: Int64;
begin
  ADest.Clear;
  if AStream.Size < 16 then
    raise Exception.Create('Truncated MQTMGLBL header');
  AStream.Position := 0;
  if not ReadFourCC(AStream, 0, ID) or (ID <> 'MQTM') then
    raise Exception.Create('Not an MQTMGLBL file');
  if not ReadFourCC(AStream, 4, ID) or (ID <> 'GLBL') then
    raise Exception.Create('Not an MQTMGLBL file');
  if not ReadBE32(AStream, 8, HeaderSize) then
    raise Exception.Create('Missing MQTMGLBL header length');
  if not ReadLE32(AStream, 12, Version) then
    raise Exception.Create('Missing MQTMGLBL version field');
  if (HeaderSize < 4) or (HeaderSize > 1024 * 1024) or
     not IsRangeValid(12, HeaderSize, AStream.Size) then
    raise Exception.CreateFmt('Invalid MQTMGLBL header length: %d', [HeaderSize]);

  P := 12 + HeaderSize;
  ADest.Add('Format=MQTMGLBL');
  ADest.Add('FileSize=' + IntToStr(AStream.Size));
  ADest.Add('HeaderLength=' + IntToStr(HeaderSize));
  ADest.Add('VersionFieldLE=' + IntToStr(Version));
  ADest.Add('RecordsOffset=' + IntToStr(P));
  ChunkCount := 0;

  // These records are FourCC + big-endian length + opaque payload. Do not
  // interpret their payloads here; several later bytes in SQT files are
  // driver/UI-specific binary tables and are intentionally left untouched.
  while IsRangeValid(P, 8, AStream.Size) do
  begin
    if not ReadFourCC(AStream, P, ID) or not IsPrintableFourCC(ID) then Break;
    if not ReadBE32(AStream, P + 4, ChunkSize) then Break;
    if not IsRangeValid(P + 8, ChunkSize, AStream.Size) then Break;
    DataEnd := P + 8 + ChunkSize;
    ADest.Add(Format('RECORD %d ID="%s" offset=%d size=%d',
      [ChunkCount, String(ID), P, ChunkSize]));
    Inc(ChunkCount);
    if DataEnd <= P then Break;
    P := DataEnd;
  end;

  TailSize := AStream.Size - P;
  ADest.Add('RecognizedRecords=' + IntToStr(ChunkCount));
  ADest.Add('OpaqueTailOffset=' + IntToStr(P));
  ADest.Add('OpaqueTailSize=' + IntToStr(TailSize));
  if TailSize > 0 then
    ADest.Add('OpaqueTailNote=Not decoded; preserve byte-for-byte');
end;

procedure InspectSysXDesc(AStream: TStream; ADest: TStrings);
var
  Chunks: TContainerChunks;
  Frames: TSysExFrames;
  I: Integer;
  FormType: AnsiString;
begin
  ADest.Clear;
  ScanChunkContainers(AStream, Chunks);
  ScanSysEx(AStream, Frames, True);
  ADest.Add('Format=SysXDesc candidate');
  ADest.Add('FileSize=' + IntToStr(AStream.Size));
  FormType := '';
  if (AStream.Size >= 12) and ReadFourCC(AStream, 8, FormType) then
    ADest.Add('FormType=' + String(FormType));
  for I := 0 to High(Chunks) do
    ADest.Add(Format('CHUNK %d ID="%s" offset=%d size=%d parent=%d depth=%d',
      [I, String(Chunks[I].ID), Chunks[I].Offset, Chunks[I].DataSize,
       Chunks[I].ParentIndex, Chunks[I].Depth]));
  ADest.Add('SysExFrames=' + IntToStr(Length(Frames)));
  for I := 0 to High(Frames) do
    ADest.Add(Format('SYSEX %d offset=%d length=%d terminated=%s seven_bit=%s',
      [I, Frames[I].Offset, Frames[I].Length,
       BoolToStr(Frames[I].Terminated, True),
       BoolToStr(Frames[I].SevenBitData, True)]));
end;

procedure InspectMQDriverFile(AStream: TStream; ADest: TStrings);
var
  Sig: AnsiString;
begin
  if AStream.Size < 4 then
    raise Exception.Create('File too short to identify');
  if not ReadFourCC(AStream, 0, Sig) then
    raise Exception.Create('Cannot read file signature');
  if Sig = 'MQTM' then
    InspectMQTMGLBL(AStream, ADest)
  else if Sig = 'FORM' then
    InspectSysXDesc(AStream, ADest)
  else
    raise Exception.CreateFmt('Unsupported MQ driver/resource signature: "%s"',
      [String(Sig)]);
end;

end.
