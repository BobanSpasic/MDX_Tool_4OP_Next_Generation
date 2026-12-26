unit untMQSQLBLibrary;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

procedure ExtractSQLBLibrary(AStream: TStream; const AOutputDir: string;
  ADest: TStrings);

implementation

uses untBinaryUtils, untContainerScanner;

procedure AnalyzeBody(AStream: TStream; AOffset, ASize: Int64;
  out AFrameCount, ASevenBitFrames, AIncompleteStarts: Integer);
var
  I: Int64;
  B: Byte;
  InFrame, SevenBit: Boolean;
begin
  AFrameCount := 0;
  ASevenBitFrames := 0;
  AIncompleteStarts := 0;
  InFrame := False;
  SevenBit := True;
  AStream.Position := AOffset;
  for I := 0 to ASize - 1 do
  begin
    if AStream.Read(B, 1) <> 1 then Break;
    if not InFrame then
    begin
      if B = $F0 then
      begin
        InFrame := True;
        SevenBit := True;
      end;
    end
    else if B = $F7 then
    begin
      Inc(AFrameCount);
      if SevenBit then Inc(ASevenBitFrames);
      InFrame := False;
    end
    else if (B >= $80) then
      SevenBit := False;
  end;
  if InFrame then Inc(AIncompleteStarts);
end;



procedure CopyRange(AInput: TStream; AOffset, ALength: Int64;
  const AFileName: string);
var
  Output: TFileStream;
begin
  if (ALength < 0) or not IsRangeValid(AOffset, ALength, AInput.Size) then
    raise Exception.CreateFmt('Invalid extraction range at %d (%d bytes)',
      [AOffset, ALength]);
  ForceDirectories(ExtractFileDir(AFileName));
  Output := TFileStream.Create(AFileName, fmCreate);
  try
    AInput.Position := AOffset;
    if ALength > 0 then Output.CopyFrom(AInput, ALength);
  finally
    Output.Free;
  end;
end;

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

function IsSQLBRoot(AStream: TStream): Boolean;
var
  ID: AnsiString;
begin
  Result := False;
  if AStream.Size < 12 then Exit;
  if not ReadFourCC(AStream, 0, ID) or (ID <> 'LIST') then Exit;
  if not ReadFourCC(AStream, 8, ID) or (ID <> 'SQLB') then Exit;
  Result := True;
end;

procedure ExtractSQLBLibrary(AStream: TStream; const AOutputDir: string;
  ADest: TStrings);
var
  Chunks: TContainerChunks;
  I, J, BankIndex, BodyIndex, PropertyCount, BankCount, BodyCount: Integer;
  RootSize: LongWord;
  RootEnd: Int64;
  ID, FormType: AnsiString;
  BankDir, FileName: string;
  BankBodyCount: Integer;
  FrameCount, SevenBitFrames, IncompleteStarts: Integer;
  TotalCompleteFrames, TotalSevenBitFrames, TotalIncompleteStarts: Int64;
  BodiesWithFrames, BodiesWithoutFrames: Integer;
  TotalBodyBytes, MinBodySize, MaxBodySize: Int64;
begin
  ADest.Clear;
  if not IsSQLBRoot(AStream) then
    raise Exception.Create('Not a LIST SQLB MidiQuest library');
  if not ReadFourCC(AStream, 0, ID) or (ID <> 'LIST') then
    raise Exception.Create('Invalid SQLB LIST header');
  if not ReadBE32(AStream, 4, RootSize) then
    raise Exception.Create('Missing SQLB LIST size');
  RootEnd := 8 + Int64(RootSize);
  if (RootSize < 4) or (RootEnd > AStream.Size) then
    raise Exception.Create('SQLB LIST size exceeds file boundary');

  ScanChunkContainers(AStream, Chunks);
  if (Length(Chunks) = 0) or (Chunks[0].ID <> 'LIST') then
    raise Exception.Create('SQLB root was not recognized by chunk scanner');

  ForceDirectories(AOutputDir);
  ForceDirectories(IncludeTrailingPathDelimiter(AOutputDir) + 'banks');
  ForceDirectories(IncludeTrailingPathDelimiter(AOutputDir) + 'properties');

  PropertyCount := 0;
  BankCount := 0;
  BodyCount := 0;
  TotalCompleteFrames := 0;
  TotalSevenBitFrames := 0;
  TotalIncompleteStarts := 0;
  BodiesWithFrames := 0;
  BodiesWithoutFrames := 0;
  TotalBodyBytes := 0;
  MinBodySize := High(Int64);
  MaxBodySize := 0;
  ADest.Add('Format=MidiQuestSQLBLibrary');
  ADest.Add('FileSize=' + IntToStr(AStream.Size));
  ADest.Add('RootType=LIST SQLB');
  ADest.Add('RootDeclaredSize=' + IntToStr(RootSize));

  for I := 1 to High(Chunks) do
    if (Chunks[I].ParentIndex = 0) and (Chunks[I].ID = 'PROP') then
    begin
      Inc(PropertyCount);
      FileName := IncludeTrailingPathDelimiter(AOutputDir) + 'properties' +
        PathDelim + Format('prop_%4.4d.bin', [PropertyCount - 1]);
      CopyRange(AStream, Chunks[I].Offset,
        8 + Chunks[I].DataSize, FileName);
      ADest.Add(Format('PROPERTY index=%d offset=%d size=%d file="properties/%s"',
        [PropertyCount - 1, Chunks[I].Offset, Chunks[I].DataSize,
         ExtractFileName(FileName)]));
    end;

  for I := 1 to High(Chunks) do
  begin
    if (Chunks[I].ParentIndex <> 0) or (Chunks[I].ID <> 'FORM') or
       (Chunks[I].DataSize < 4) then Continue;
    if not ReadFourCC(AStream, Chunks[I].DataOffset, FormType) or
       (FormType <> 'BANK') then Continue;

    BankIndex := BankCount;
    Inc(BankCount);
    BankDir := IncludeTrailingPathDelimiter(AOutputDir) + 'banks' +
      PathDelim + Format('bank_%4.4d', [BankIndex]);
    ForceDirectories(BankDir);
    CopyRange(AStream, Chunks[I].Offset, 8 + Chunks[I].DataSize,
      BankDir + PathDelim + 'bank_record.form');

    ADest.Add(Format('BANK index=%d offset=%d form_size=%d path="banks/%s/"',
      [BankIndex, Chunks[I].Offset, Chunks[I].DataSize,
       ExtractFileName(BankDir)]));
    BankBodyCount := 0;

    for J := 1 to High(Chunks) do
      if Chunks[J].ParentIndex = I then
      begin
        if Chunks[J].ID = 'BODY' then
        begin
          BodyIndex := BankBodyCount;
          Inc(BankBodyCount);
          Inc(BodyCount);
          FileName := BankDir + PathDelim +
            Format('body_%4.4d.bin', [BodyIndex]);
          CopyRange(AStream, Chunks[J].DataOffset, Chunks[J].DataSize,
            FileName);
          AnalyzeBody(AStream, Chunks[J].DataOffset, Chunks[J].DataSize,
            FrameCount, SevenBitFrames, IncompleteStarts);
          Inc(TotalCompleteFrames, FrameCount);
          Inc(TotalSevenBitFrames, SevenBitFrames);
          Inc(TotalIncompleteStarts, IncompleteStarts);
          Inc(TotalBodyBytes, Chunks[J].DataSize);
          if Chunks[J].DataSize < MinBodySize then MinBodySize := Chunks[J].DataSize;
          if Chunks[J].DataSize > MaxBodySize then MaxBodySize := Chunks[J].DataSize;
          if FrameCount > 0 then Inc(BodiesWithFrames)
          else Inc(BodiesWithoutFrames);
          ADest.Add(Format('BODY_ANALYSIS bank=%d index=%d complete_sysex=%d seven_bit_complete=%d incomplete_f0=%d',
            [BankIndex, BodyIndex, FrameCount, SevenBitFrames, IncompleteStarts]));
          ADest.Add(Format('BODY bank=%d index=%d offset=%d size=%d file="banks/%s/%s"',
            [BankIndex, BodyIndex, Chunks[J].DataOffset, Chunks[J].DataSize,
             ExtractFileName(BankDir), ExtractFileName(FileName)]));
        end
        else
          ADest.Add(Format('BANK_CHUNK bank=%d id="%s" offset=%d size=%d',
            [BankIndex, String(Chunks[J].ID), Chunks[J].Offset,
             Chunks[J].DataSize]));
      end;
    ADest.Add(Format('BANK_BODY_COUNT bank=%d count=%d',
      [BankIndex, BankBodyCount]));
  end;

  ADest.Add('PropertyRecords=' + IntToStr(PropertyCount));
  ADest.Add('BankRecords=' + IntToStr(BankCount));
  ADest.Add('BodyPayloads=' + IntToStr(BodyCount));
  ADest.Add('BodyTotalBytes=' + IntToStr(TotalBodyBytes));
  if BodyCount > 0 then
  begin
    ADest.Add('BodyMinSize=' + IntToStr(MinBodySize));
    ADest.Add('BodyMaxSize=' + IntToStr(MaxBodySize));
  end;
  ADest.Add('BodiesWithCompleteSysEx=' + IntToStr(BodiesWithFrames));
  ADest.Add('BodiesWithoutCompleteSysEx=' + IntToStr(BodiesWithoutFrames));
  ADest.Add('CompleteSysExFrames=' + IntToStr(TotalCompleteFrames));
  ADest.Add('SevenBitCompleteSysExFrames=' + IntToStr(TotalSevenBitFrames));
  ADest.Add('IncompleteF0Starts=' + IntToStr(TotalIncompleteStarts));
  if BankCount = 0 then
    ADest.Add('Warning=No direct FORM BANK records found under LIST SQLB');
end;

end.
