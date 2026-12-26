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

function ReadBE16(AStream: TStream; AOffset: Int64; out AValue: Word): Boolean;
var
  B: array[0..1] of Byte;
begin
  Result := False;
  AValue := 0;
  if not IsRangeValid(AOffset, 2, AStream.Size) then Exit;
  AStream.Position := AOffset;
  if AStream.Read(B, SizeOf(B)) <> SizeOf(B) then Exit;
  AValue := (Word(B[0]) shl 8) or Word(B[1]);
  Result := True;
end;

function ReadHexBytes(AStream: TStream; AOffset, ALength: Int64): string;
var
  B: array of Byte;
  I: Integer;
begin
  Result := '';
  if (ALength < 0) or (ALength > 1024 * 1024) or
     not IsRangeValid(AOffset, ALength, AStream.Size) then Exit;
  SetLength(B, ALength);
  if ALength > 0 then
  begin
    AStream.Position := AOffset;
    if AStream.Read(B[0], ALength) <> ALength then Exit;
  end;
  for I := 0 to High(B) do
  begin
    if I > 0 then Result := Result + ' ';
    Result := Result + IntToHex(B[I], 2);
  end;
end;

function ReadASCIIBytes(AStream: TStream; AOffset, ALength: Int64): string;
var
  B: array of Byte;
  I: Integer;
begin
  Result := '';
  if (ALength < 0) or (ALength > 1024 * 1024) or
     not IsRangeValid(AOffset, ALength, AStream.Size) then Exit;
  SetLength(B, ALength);
  if ALength > 0 then
  begin
    AStream.Position := AOffset;
    if AStream.Read(B[0], ALength) <> ALength then Exit;
  end;
  for I := 0 to High(B) do
    if (B[I] >= $20) and (B[I] <= $7E) then
      Result := Result + AnsiChar(B[I])
    else
      Result := Result + '.';
end;

procedure InspectSysXDataRecords(AStream: TStream; ADest: TStrings);
var
  Chunks: TContainerChunks;
  I, J, DataIndex, DescCount: Integer;
  SelectorCount, TemplateLength: Word;
  SelectorOffset, TemplateLengthOffset, TemplateOffset, TailOffset: Int64;
  SelectorRaw: LongWord;
  DescFound: Boolean;
  TailSize: Int64;
  TemplateFirst, TemplateLast: Byte;
begin
  ScanChunkContainers(AStream, Chunks);
  DescFound := False;
  DescCount := -1;
  DataIndex := 0;
  for I := 0 to High(Chunks) do
    if (Chunks[I].ParentIndex = 0) and (Chunks[I].ID = 'DESC') and
       (Chunks[I].DataSize = 4) then
    begin
      if ReadBE32(AStream, Chunks[I].DataOffset, SelectorRaw) then
      begin
        DescCount := SelectorRaw;
        DescFound := True;
      end;
    end;

  if DescFound then
    ADest.Add('DescriptorDataRecordCount=' + IntToStr(DescCount));
  for I := 0 to High(Chunks) do
    if (Chunks[I].ParentIndex = 0) and (Chunks[I].ID = 'DATA') then
    begin
      Inc(DataIndex);
      ADest.Add(Format('DATA_RECORD %d offset=%d payload_size=%d',
        [DataIndex - 1, Chunks[I].DataOffset, Chunks[I].DataSize]));
      if Chunks[I].DataSize < 26 then
      begin
        ADest.Add('  DecodeStatus=too-short-for-header-and-length');
        Continue;
      end;

      ADest.Add('  Header20Hex=' + ReadHexBytes(AStream,
        Chunks[I].DataOffset, 20));
      if not ReadBE16(AStream, Chunks[I].DataOffset + 20, SelectorCount) then
      begin
        ADest.Add('  DecodeStatus=missing-selector-count');
        Continue;
      end;
      ADest.Add('  SelectorCount=' + IntToStr(SelectorCount));
      ADest.Add('  SelectorReservedHex=' + ReadHexBytes(AStream,
        Chunks[I].DataOffset + 22, 2));

      if SelectorCount > 4096 then
      begin
        ADest.Add('  DecodeStatus=unreasonable-selector-count');
        Continue;
      end;
      SelectorOffset := Chunks[I].DataOffset + 24;
      TemplateLengthOffset := SelectorOffset + Int64(SelectorCount) * 4;
      if not IsRangeValid(SelectorOffset, Int64(SelectorCount) * 4 + 2,
        Chunks[I].DataOffset + Chunks[I].DataSize) then
      begin
        ADest.Add('  DecodeStatus=selector-table-exceeds-DATA-boundary');
        Continue;
      end;

      for J := 0 to SelectorCount - 1 do
      begin
        if not ReadBE32(AStream, SelectorOffset + Int64(J) * 4,
          SelectorRaw) then Break;
        ADest.Add(Format('  SELECTOR %d raw=0x%s fixed16_16_integer=%d fraction=%d',
          [J, IntToHex(SelectorRaw, 8), SelectorRaw shr 16,
           SelectorRaw and $FFFF]));
      end;

      if not ReadBE16(AStream, TemplateLengthOffset, TemplateLength) then
      begin
        ADest.Add('  DecodeStatus=missing-template-length');
        Continue;
      end;
      TemplateOffset := TemplateLengthOffset + 2;
      if not IsRangeValid(TemplateOffset, TemplateLength,
        Chunks[I].DataOffset + Chunks[I].DataSize) then
      begin
        ADest.Add('  DecodeStatus=template-exceeds-DATA-boundary');
        Continue;
      end;

      ADest.Add('  TemplateLength=' + IntToStr(TemplateLength));
      ADest.Add('  TemplateHex=' + ReadHexBytes(AStream,
        TemplateOffset, TemplateLength));
      ADest.Add('  TemplateASCII=' + ReadASCIIBytes(AStream,
        TemplateOffset, TemplateLength));
      if TemplateLength > 0 then
      begin
        AStream.Position := TemplateOffset;
        AStream.Read(TemplateFirst, 1);
        AStream.Position := TemplateOffset + TemplateLength - 1;
        AStream.Read(TemplateLast, 1);
        ADest.Add('  TemplateStartsF0=' + BoolToStr(TemplateFirst = $F0, True));
        ADest.Add('  TemplateEndsF7=' + BoolToStr(TemplateLast = $F7, True));
      end;

      TailOffset := TemplateOffset + TemplateLength;
      TailSize := Chunks[I].DataOffset + Chunks[I].DataSize - TailOffset;
      ADest.Add('  TrailingMetadataSize=' + IntToStr(TailSize));
      if TailSize > 0 then
        ADest.Add('  TrailingMetadataHex=' + ReadHexBytes(AStream,
          TailOffset, TailSize));
    end;
  ADest.Add('DecodedDATARecords=' + IntToStr(DataIndex));
  if DescFound then
  begin
    ADest.Add('DescriptorCountMatchesDataChunks=' +
      BoolToStr(DescCount = DataIndex, True));
    if DescCount <> DataIndex then
      ADest.Add('Warning=DESC count differs from bounded DATA chunk count');
  end;
end;

procedure InspectSysXDesc(AStream: TStream; ADest: TStrings);
begin
  // The on-disk structure is standard FORM with type SYSX and child chunks
  // DESC and DATA. The concatenated label "SYSXDESC" is not an eight-byte type.
  InspectIFFResource(AStream, ADest, 'SYSX', 'SysXDesc', True);
  InspectSysXDataRecords(AStream, ADest);
end;

procedure InspectSQD3STRG(AStream: TStream; ADest: TStrings);
begin
  // SQD3 resources are FORM SQD3 containers; STRG and subsequent records are
  // ordinary bounded IFF-style chunks. Their payload meanings remain opaque.
  InspectIFFResource(AStream, ADest, 'SQD3', 'SQD3STRG', False);
end;

procedure DescribeOpaqueChunk(AStream: TStream; const AChunk: TContainerChunk;
  ADest: TStrings);
var
  Counts: array[0..255] of QWord;
  Buffer: array[0..4095] of Byte;
  Remaining, ToRead, I, Distinct: Int64;
  N: LongInt;
  Entropy, Probability: Double;
  PrefixLength: Int64;
begin
  FillChar(Counts, SizeOf(Counts), 0);
  Distinct := 0;
  Remaining := AChunk.DataSize;
  AStream.Position := AChunk.DataOffset;
  while Remaining > 0 do
  begin
    ToRead := Remaining;
    if ToRead > SizeOf(Buffer) then ToRead := SizeOf(Buffer);
    N := AStream.Read(Buffer, ToRead);
    if N <= 0 then Break;
    for I := 0 to N - 1 do Inc(Counts[Buffer[I]]);
    Dec(Remaining, N);
  end;
  if Remaining <> 0 then
  begin
    ADest.Add('  OpaqueStatsStatus=short-read');
    Exit;
  end;

  Entropy := 0;
  for I := 0 to 255 do
    if Counts[I] > 0 then
    begin
      Inc(Distinct);
      Probability := Counts[I] / AChunk.DataSize;
      Entropy := Entropy - Probability * (Ln(Probability) / Ln(2.0));
    end;
  ADest.Add(Format('  OpaqueStats bytes=%d distinct_byte_values=%d entropy_bits_per_byte=%.4f',
    [AChunk.DataSize, Distinct, Entropy]));
  PrefixLength := AChunk.DataSize;
  if PrefixLength > 24 then PrefixLength := 24;
  ADest.Add('  OpaquePrefixHex=' + ReadHexBytes(AStream,
    AChunk.DataOffset, PrefixLength));
end;

procedure InspectSYN9Channel(AStream: TStream; ADest: TStrings);
var
  Chunks: TContainerChunks;
  I: Integer;
begin
  // Instrument channel/driver resources use FORM SYN9 with CHNL, SHDR, FILE,
  // TRAN, RECV and optional AUDI/XTRA chunks. Their opaque payload statistics
  // are descriptive fingerprints only, not evidence of encryption/compression.
  InspectIFFResource(AStream, ADest, 'SYN9', 'SYN9Channel', False);
  ScanChunkContainers(AStream, Chunks);
  for I := 0 to High(Chunks) do
    if Chunks[I].ParentIndex = 0 then
    begin
      if Chunks[I].ID = 'CHNL' then
        ADest.Add('CHNLHex=' + ReadHexBytes(AStream,
          Chunks[I].DataOffset, Chunks[I].DataSize))
      else if Chunks[I].ID = 'FILE' then
        ADest.Add('FILEPayloadASCII=' + ReadASCIIBytes(AStream,
          Chunks[I].DataOffset, Chunks[I].DataSize))
      else if (Chunks[I].ID = 'SHDR') or (Chunks[I].ID = 'TRAN') or
              (Chunks[I].ID = 'RECV') or (Chunks[I].ID = 'AUDI') or
              (Chunks[I].ID = 'XTRA') then
      begin
        ADest.Add('OPAQUE_CHUNK ID="' + String(Chunks[I].ID) + '"');
        DescribeOpaqueChunk(AStream, Chunks[I], ADest);
      end;
    end;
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
