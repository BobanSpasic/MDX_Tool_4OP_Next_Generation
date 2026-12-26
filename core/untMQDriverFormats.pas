unit untMQDriverFormats;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

procedure InspectMQTMGLBL(AStream: TStream; ADest: TStrings);
procedure InspectSysXDesc(AStream: TStream; ADest: TStrings);
procedure InspectSQD3STRG(AStream: TStream; ADest: TStrings);
procedure InspectSYN9Channel(AStream: TStream; ADest: TStrings);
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
  HeaderSize, Version, ChunkSize: LongWord;
  P, DataEnd, ChunkCount, TailSize: Int64;
  ID: AnsiString;
begin
  ADest.Clear;
  if AStream.Size < 16 then
    raise Exception.Create('Truncated MQTMGLBL header');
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

  // Record payloads are deliberately opaque. The SQT samples contain a
  // sizeable driver/UI-specific binary tail after this typed record directory.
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

procedure InspectIFFResource(AStream: TStream; ADest: TStrings;
  const AExpectedType, AFormatName: AnsiString; AIncludeSysEx: Boolean);
var
  Chunks: TContainerChunks;
  Frames: TSysExFrames;
  FormType, ID: AnsiString;
  FormSize: LongWord;
  I: Integer;
begin
  ADest.Clear;
  if AStream.Size < 12 then
    raise Exception.Create('Truncated FORM resource');
  if not ReadFourCC(AStream, 0, ID) or (ID <> 'FORM') then
    raise Exception.Create('Not a FORM resource');
  if not ReadBE32(AStream, 4, FormSize) or (FormSize < 4) or
     not IsRangeValid(8, FormSize, AStream.Size) then
    raise Exception.Create('Invalid FORM resource size');
  if not ReadFourCC(AStream, 8, FormType) or (FormType <> AExpectedType) then
    raise Exception.CreateFmt('Unexpected FORM type; expected %s', [String(AExpectedType)]);

  ScanChunkContainers(AStream, Chunks);
  ADest.Add('Format=' + String(AFormatName));
  ADest.Add('FileSize=' + IntToStr(AStream.Size));
  ADest.Add('FormType=' + String(FormType));
  for I := 0 to High(Chunks) do
    ADest.Add(Format('CHUNK %d ID="%s" offset=%d size=%d parent=%d depth=%d',
      [I, String(Chunks[I].ID), Chunks[I].Offset, Chunks[I].DataSize,
       Chunks[I].ParentIndex, Chunks[I].Depth]));

  if AIncludeSysEx then
  begin
    ScanSysEx(AStream, Frames, True);
    ADest.Add('SysExFrames=' + IntToStr(Length(Frames)));
    for I := 0 to High(Frames) do
      ADest.Add(Format('SYSEX %d offset=%d length=%d terminated=%s seven_bit=%s',
        [I, Frames[I].Offset, Frames[I].Length,
         BoolToStr(Frames[I].Terminated, True),
         BoolToStr(Frames[I].SevenBitData, True)]));
  end;
end;

procedure InspectSysXDesc(AStream: TStream; ADest: TStrings);
begin
  // The on-disk structure is standard FORM with type SYSX and child chunks
  // DESC and DATA. The concatenated label "SYSXDESC" is not an eight-byte type.
  InspectIFFResource(AStream, ADest, 'SYSX', 'SysXDesc', True);
end;

procedure InspectSQD3STRG(AStream: TStream; ADest: TStrings);
begin
  // SQD3 resources are FORM SQD3 containers; STRG and subsequent records are
  // ordinary bounded IFF-style chunks. Their payload meanings remain opaque.
  InspectIFFResource(AStream, ADest, 'SQD3', 'SQD3STRG', False);
end;

procedure InspectSYN9Channel(AStream: TStream; ADest: TStrings);
begin
  // Instrument channel/driver resources use FORM SYN9 with CHNL, SHDR, FILE,
  // TRAN, RECV and optional AUDI/XTRA chunks. The binary payloads are opaque.
  InspectIFFResource(AStream, ADest, 'SYN9', 'SYN9Channel', False);
end;

procedure InspectMQDriverFile(AStream: TStream; ADest: TStrings);
var
  Sig, FormType: AnsiString;
begin
  if AStream.Size < 4 then
    raise Exception.Create('File too short to identify');
  if not ReadFourCC(AStream, 0, Sig) then
    raise Exception.Create('Cannot read file signature');
  if Sig = 'MQTM' then
    InspectMQTMGLBL(AStream, ADest)
  else if Sig = 'FORM' then
  begin
    if not ReadFourCC(AStream, 8, FormType) then
      raise Exception.Create('Truncated FORM resource type');
    if FormType = 'SYSX' then
      InspectSysXDesc(AStream, ADest)
    else if FormType = 'SQD3' then
      InspectSQD3STRG(AStream, ADest)
    else if FormType = 'SYN9' then
      InspectSYN9Channel(AStream, ADest)
    else
      raise Exception.CreateFmt('Unsupported FORM resource type: "%s"',
        [String(FormType)]);
  end
  else
    raise Exception.CreateFmt('Unsupported MQ driver/resource signature: "%s"',
      [String(Sig)]);
end;

end.
