unit untMQSQLBLibrary;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

procedure ExtractSQLBLibrary(AStream: TStream; const AOutputDir: string;
  ADest: TStrings);

implementation

uses untBinaryUtils, untContainerScanner, untSHA256;

type
  TSQLBBodyRef = record
    BankIndex: Integer;
    BodyIndex: Integer;
    Offset: Int64;
    Size: Int64;
    SHA256: string;
  end;
  TSQLBBodyRefs = array of TSQLBBodyRef;

  TBytePresence = array[0..31] of Byte;
  TPositionSets = array of TBytePresence;
  TBodySizeStats = record
    BodySize: Integer;
    RecordCount: Int64;
    Positions: TPositionSets;
  end;
  TBodySizeStatsArray = array of TBodySizeStats;

function FindBodySizeStats(var AStats: TBodySizeStatsArray;
  ASize: Integer): Integer;
var
  I, N: Integer;
begin
  for I := 0 to High(AStats) do
    if AStats[I].BodySize = ASize then Exit(I);
  N := Length(AStats);
  SetLength(AStats, N + 1);
  AStats[N].BodySize := ASize;
  AStats[N].RecordCount := 0;
  SetLength(AStats[N].Positions, ASize);
  Result := N;
end;

procedure AddBodyPositionStats(AStream: TStream;
  var AStats: TBodySizeStatsArray; AOffset: Int64; ASize: Int64);
var
  GroupIndex: Integer;
  I: Int64;
  B: Byte;
  SavePos: Int64;
begin
  { Position-by-position comparison is intentionally bounded to avoid
    allocating unbounded analysis memory for arbitrary large BODY records. }
  if (ASize <= 0) or (ASize > 4096) then Exit;
  GroupIndex := FindBodySizeStats(AStats, Integer(ASize));
  Inc(AStats[GroupIndex].RecordCount);
  SavePos := AStream.Position;
  try
    AStream.Position := AOffset;
    for I := 0 to ASize - 1 do
    begin
      AStream.ReadBuffer(B, 1);
      AStats[GroupIndex].Positions[I][B shr 3] :=
        AStats[GroupIndex].Positions[I][B shr 3] or
        (1 shl (B and 7));
    end;
  finally
    AStream.Position := SavePos;
  end;
end;

procedure ReportBodyPositionStats(const AStats: TBodySizeStatsArray;
  ADest: TStrings);
var
  G, P, V, DistinctCount, InvariantCount, VariableCount: Integer;
  Values: string;
begin
  for G := 0 to High(AStats) do
  begin
    InvariantCount := 0;
    VariableCount := 0;
    for P := 0 to High(AStats[G].Positions) do
    begin
      DistinctCount := 0;
      for V := 0 to 255 do
        if (AStats[G].Positions[P][V shr 3] and
          (1 shl (V and 7))) <> 0 then Inc(DistinctCount);
      if DistinctCount = 1 then Inc(InvariantCount)
      else if DistinctCount > 1 then Inc(VariableCount);
    end;
    ADest.Add(Format('BODY_POSITION_VARIABILITY size=%d records=%d positions=%d invariant=%d variable=%d',
      [AStats[G].BodySize, AStats[G].RecordCount,
       Length(AStats[G].Positions), InvariantCount, VariableCount]));
    for P := 0 to High(AStats[G].Positions) do
    begin
      DistinctCount := 0;
      Values := '';
      for V := 0 to 255 do
        if (AStats[G].Positions[P][V shr 3] and
          (1 shl (V and 7))) <> 0 then
        begin
          Inc(DistinctCount);
          if Values <> '' then Values := Values + ',';
          Values := Values + '$' + IntToHex(V, 2);
        end;
      if DistinctCount > 1 then
        ADest.Add(Format('BODY_POSITION size=%d offset=%d distinct=%d values=%s',
          [AStats[G].BodySize, P, DistinctCount, Values]))
      else if DistinctCount = 1 then
        ADest.Add(Format('BODY_POSITION_FIXED size=%d offset=%d value=%s',
          [AStats[G].BodySize, P, Values]));
    end;
  end;
end;

function ReadByteAt(AStream: TStream; AOffset: Int64): Byte;
var
  SavePos: Int64;
begin
  SavePos := AStream.Position;
  try
    AStream.Position := AOffset;
    AStream.ReadBuffer(Result, 1);
  finally
    AStream.Position := SavePos;
  end;
end;

function BodyRangesEqual(AStream: TStream; AOffset1, AOffset2,
  ASize: Int64): Boolean;
var
  SavePos, Remaining, Count: Int64;
  Buffer1, Buffer2: array[0..4095] of Byte;
begin
  Result := False;
  if ASize < 0 then Exit;
  if not IsRangeValid(AOffset1, ASize, AStream.Size) or
     not IsRangeValid(AOffset2, ASize, AStream.Size) then Exit;
  SavePos := AStream.Position;
  try
    Remaining := ASize;
    while Remaining > 0 do
    begin
      Count := Remaining;
      if Count > SizeOf(Buffer1) then Count := SizeOf(Buffer1);
      AStream.Position := AOffset1 + (ASize - Remaining);
      AStream.ReadBuffer(Buffer1, Count);
      AStream.Position := AOffset2 + (ASize - Remaining);
      AStream.ReadBuffer(Buffer2, Count);
      if not CompareMem(@Buffer1[0], @Buffer2[0], Count) then Exit;
      Dec(Remaining, Count);
    end;
    Result := True;
  finally
    AStream.Position := SavePos;
  end;
end;

function BodyRangeSHA256(AStream: TStream; AOffset, ASize: Int64): string;
var
  Temp: TMemoryStream;
begin
  if not IsRangeValid(AOffset, ASize, AStream.Size) then
    raise Exception.Create('Invalid BODY range while calculating SHA-256');
  Temp := TMemoryStream.Create;
  try
    AStream.Position := AOffset;
    if ASize > 0 then Temp.CopyFrom(AStream, ASize);
    Temp.Position := 0;
    Result := SHA256StreamHex(Temp);
  finally
    Temp.Free;
  end;
end;

procedure AddBodyRef(AStream: TStream; var ARefs: TSQLBBodyRefs;
  ABank, ABody: Integer; AOffset, ASize: Int64);
var
  N: Integer;
begin
  N := Length(ARefs);
  SetLength(ARefs, N + 1);
  ARefs[N].BankIndex := ABank;
  ARefs[N].BodyIndex := ABody;
  ARefs[N].Offset := AOffset;
  ARefs[N].Size := ASize;
  ARefs[N].SHA256 := BodyRangeSHA256(AStream, AOffset, ASize);
end;

procedure AddByteHistogram(AList: TStrings; ASize: Int64; AValue: Byte);
var
  Key: string;
  N: Integer;
begin
  Key := IntToStr(ASize) + ':' + IntToHex(AValue, 2);
  N := AList.IndexOfName(Key);
  if N < 0 then
    AList.Add(Key + '=1')
  else
    AList.ValueFromIndex[N] := IntToStr(StrToInt(AList.ValueFromIndex[N]) + 1);
end;

procedure AnalyzeBody(AStream: TStream; AOffset, ASize: Int64;
  out AFrameCount, ASevenBitFrames, AIncompleteStarts: Integer;
  out ALastF7Offset, ATrailingAfterLastF7: Int64);
var
  I: Int64;
  B: Byte;
  InFrame, SevenBit: Boolean;
begin
  AFrameCount := 0;
  ASevenBitFrames := 0;
  AIncompleteStarts := 0;
  ALastF7Offset := -1;
  ATrailingAfterLastF7 := -1;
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
      ALastF7Offset := I;
      Inc(AFrameCount);
      if SevenBit then Inc(ASevenBitFrames);
      InFrame := False;
    end
    else if (B >= $80) then
      SevenBit := False;
  end;
  if InFrame then Inc(AIncompleteStarts);
  if ALastF7Offset >= 0 then
    ATrailingAfterLastF7 := ASize - ALastF7Offset - 1;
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

procedure ExtractBodyFrameCandidates(AStream: TStream; AOffset, ASize: Int64;
  const AFrameDir: string; ABank, ABody: Integer; ADest: TStrings;
  out AFrameCount: Integer);
var
  I, FrameStart, FrameSize: Int64;
  B: Byte;
  InFrame: Boolean;
  FrameFile, RelativePath: string;
begin
  AFrameCount := 0;
  InFrame := False;
  AStream.Position := AOffset;
  for I := 0 to ASize - 1 do
  begin
    AStream.ReadBuffer(B, 1);
    if not InFrame then
    begin
      if B = $F0 then
      begin
        InFrame := True;
        FrameStart := I;
      end;
    end
    else if B = $F7 then
    begin
      FrameSize := I - FrameStart + 1;
      FrameFile := Format('body_%4.4d_frame_%4.4d.bin',
        [ABody, AFrameCount]);
      RelativePath := 'frames/' + FrameFile;
      CopyRange(AStream, AOffset + FrameStart, FrameSize,
        IncludeTrailingPathDelimiter(AFrameDir) + FrameFile);
      ADest.Add(Format('BODY_FRAME_CANDIDATE bank=%d index=%d frame=%d offset=%d size=%d file="banks/bank_%4.4d/%s"',
        [ABank, ABody, AFrameCount, FrameStart, FrameSize,
         ABank, RelativePath]));
      Inc(AFrameCount);
      InFrame := False;
    end;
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
  LastF7Offset, TrailingAfterLastF7: Int64;
  ExtractedFrameCount: Integer;
  TotalCompleteFrames, TotalSevenBitFrames, TotalIncompleteStarts: Int64;
  BodiesWithFrames, BodiesWithoutFrames: Integer;
  TotalBodyBytes, MinBodySize, MaxBodySize: Int64;
  BodyRefs: TSQLBBodyRefs;
  BodyPositionStats: TBodySizeStatsArray;
  BodySizes, FirstByteCounts, LastByteCounts, FrameTrailingCounts: TStringList;
  K, L, DuplicatePairs, PrefixMatches, SuffixMatches: Integer;
  SizeKey: string;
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
  SetLength(BodyRefs, 0);
  SetLength(BodyPositionStats, 0);
  BodySizes := TStringList.Create;
  FirstByteCounts := TStringList.Create;
  LastByteCounts := TStringList.Create;
  FrameTrailingCounts := TStringList.Create;
  BodySizes.Sorted := False;
  FirstByteCounts.Sorted := False;
  LastByteCounts.Sorted := False;
  FrameTrailingCounts.Sorted := False;
  try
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
          AddBodyRef(AStream, BodyRefs, BankIndex, BodyIndex,
            Chunks[J].DataOffset, Chunks[J].DataSize);
          AddBodyPositionStats(AStream, BodyPositionStats,
            Chunks[J].DataOffset, Chunks[J].DataSize);
          if Chunks[J].DataSize > 0 then
          begin
            AddByteHistogram(FirstByteCounts, Chunks[J].DataSize,
              ReadByteAt(AStream, Chunks[J].DataOffset));
            AddByteHistogram(LastByteCounts, Chunks[J].DataSize,
              ReadByteAt(AStream, Chunks[J].DataOffset +
                Chunks[J].DataSize - 1));
          end;
          SizeKey := IntToStr(Chunks[J].DataSize);
          K := BodySizes.IndexOfName(SizeKey);
          if K < 0 then BodySizes.Add(SizeKey + '=1')
          else BodySizes.ValueFromIndex[K] := IntToStr(StrToInt(BodySizes.ValueFromIndex[K]) + 1);
          FileName := BankDir + PathDelim +
            Format('body_%4.4d.bin', [BodyIndex]);
          CopyRange(AStream, Chunks[J].DataOffset, Chunks[J].DataSize,
            FileName);
          AnalyzeBody(AStream, Chunks[J].DataOffset, Chunks[J].DataSize,
            FrameCount, SevenBitFrames, IncompleteStarts,
            LastF7Offset, TrailingAfterLastF7);
          if FrameCount > 0 then
          begin
            ExtractBodyFrameCandidates(AStream, Chunks[J].DataOffset,
              Chunks[J].DataSize, BankDir + PathDelim + 'frames',
              BankIndex, BodyIndex, ADest, ExtractedFrameCount);
            if ExtractedFrameCount <> FrameCount then
              ADest.Add(Format('Warning=FrameExtractionCountMismatch bank=%d index=%d analyzed=%d extracted=%d',
                [BankIndex, BodyIndex, FrameCount, ExtractedFrameCount]));
          end;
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
          if FrameCount > 0 then
          begin
            ADest.Add(Format('BODY_FRAME_BOUNDARY bank=%d index=%d size=%d last_f7_offset=%d trailing_bytes=%d',
              [BankIndex, BodyIndex, Chunks[J].DataSize,
               LastF7Offset, TrailingAfterLastF7]));
            SizeKey := IntToStr(Chunks[J].DataSize) + ':' +
              IntToStr(TrailingAfterLastF7);
            K := FrameTrailingCounts.IndexOfName(SizeKey);
            if K < 0 then FrameTrailingCounts.Add(SizeKey + '=1')
            else FrameTrailingCounts.ValueFromIndex[K] :=
              IntToStr(StrToInt(FrameTrailingCounts.ValueFromIndex[K]) + 1);
          end;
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
  for K := 0 to BodySizes.Count - 1 do
    ADest.Add('BODY_SIZE bytes=' + BodySizes.Names[K] +
      ' count=' + BodySizes.ValueFromIndex[K]);
  { First/last byte histograms are grouped by payload length. Empty BODY
    records are omitted because they have no boundary bytes. }
  for K := 0 to FirstByteCounts.Count - 1 do
    ADest.Add(Format('BODY_FIRST_BYTE size=%s value=$%s count=%s',
      [Copy(FirstByteCounts.Names[K], 1,
        Pos(':', FirstByteCounts.Names[K]) - 1),
       Copy(FirstByteCounts.Names[K], Pos(':', FirstByteCounts.Names[K]) + 1,
        MaxInt), FirstByteCounts.ValueFromIndex[K]]));
  for K := 0 to LastByteCounts.Count - 1 do
    ADest.Add(Format('BODY_LAST_BYTE size=%s value=$%s count=%s',
      [Copy(LastByteCounts.Names[K], 1,
        Pos(':', LastByteCounts.Names[K]) - 1),
       Copy(LastByteCounts.Names[K], Pos(':', LastByteCounts.Names[K]) + 1,
        MaxInt), LastByteCounts.ValueFromIndex[K]]));
  for K := 0 to FrameTrailingCounts.Count - 1 do
    ADest.Add(Format('BODY_FRAME_TRAILING size=%s trailing=%s count=%s',
      [Copy(FrameTrailingCounts.Names[K], 1,
        Pos(':', FrameTrailingCounts.Names[K]) - 1),
       Copy(FrameTrailingCounts.Names[K], Pos(':', FrameTrailingCounts.Names[K]) + 1,
        MaxInt), FrameTrailingCounts.ValueFromIndex[K]]));
  ReportBodyPositionStats(BodyPositionStats, ADest);
  DuplicatePairs := 0;
  PrefixMatches := 0;
  SuffixMatches := 0;
  for K := 0 to High(BodyRefs) - 1 do
    for L := K + 1 to High(BodyRefs) do
      if (BodyRefs[K].Size = BodyRefs[L].Size) and
         (BodyRefs[K].SHA256 = BodyRefs[L].SHA256) and
         BodyRangesEqual(AStream, BodyRefs[K].Offset, BodyRefs[L].Offset,
           BodyRefs[K].Size) then
      begin
        Inc(DuplicatePairs);
        ADest.Add(Format('BODY_DUPLICATE bank=%d index=%d matches_bank=%d index=%d size=%d',
          [BodyRefs[L].BankIndex, BodyRefs[L].BodyIndex,
           BodyRefs[K].BankIndex, BodyRefs[K].BodyIndex, BodyRefs[K].Size]));
      end;
  ADest.Add('BodyDuplicatePairs=' + IntToStr(DuplicatePairs));
  { Compare records whose lengths differ by exactly one byte. This tests
    whether the longer record is simply a one-byte extension of the shorter
    record, without assigning meaning to that extra byte. }
  for K := 0 to High(BodyRefs) - 1 do
    for L := K + 1 to High(BodyRefs) do
      if Abs(BodyRefs[K].Size - BodyRefs[L].Size) = 1 then
      begin
        if BodyRefs[K].Size < BodyRefs[L].Size then
        begin
          if BodyRangesEqual(AStream, BodyRefs[K].Offset,
            BodyRefs[L].Offset, BodyRefs[K].Size) then
          begin
            Inc(PrefixMatches);
            if PrefixMatches <= 50 then
              ADest.Add(Format('BODY_PREFIX_MATCH shorter_bank=%d index=%d longer_bank=%d index=%d shorter_size=%d extra_length=1 extra_value=$%.2x',
                [BodyRefs[K].BankIndex, BodyRefs[K].BodyIndex,
                 BodyRefs[L].BankIndex, BodyRefs[L].BodyIndex,
                 BodyRefs[K].Size, ReadByteAt(AStream, BodyRefs[L].Offset + BodyRefs[K].Size)]));
          end;
          if BodyRangesEqual(AStream, BodyRefs[K].Offset,
            BodyRefs[L].Offset + 1, BodyRefs[K].Size) then
          begin
            Inc(SuffixMatches);
            if SuffixMatches <= 50 then
              ADest.Add(Format('BODY_SUFFIX_MATCH shorter_bank=%d index=%d longer_bank=%d index=%d shorter_size=%d',
                [BodyRefs[K].BankIndex, BodyRefs[K].BodyIndex,
                 BodyRefs[L].BankIndex, BodyRefs[L].BodyIndex,
                 BodyRefs[K].Size]));
          end;
        end
        else
        begin
          if BodyRangesEqual(AStream, BodyRefs[L].Offset,
            BodyRefs[K].Offset, BodyRefs[L].Size) then
          begin
            Inc(PrefixMatches);
            if PrefixMatches <= 50 then
              ADest.Add(Format('BODY_PREFIX_MATCH shorter_bank=%d index=%d longer_bank=%d index=%d shorter_size=%d extra_length=1 extra_value=$%.2x',
                [BodyRefs[L].BankIndex, BodyRefs[L].BodyIndex,
                 BodyRefs[K].BankIndex, BodyRefs[K].BodyIndex,
                 BodyRefs[L].Size, ReadByteAt(AStream, BodyRefs[K].Offset + BodyRefs[L].Size)]));
          end;
          if BodyRangesEqual(AStream, BodyRefs[L].Offset,
            BodyRefs[K].Offset + 1, BodyRefs[L].Size) then
          begin
            Inc(SuffixMatches);
            if SuffixMatches <= 50 then
              ADest.Add(Format('BODY_SUFFIX_MATCH shorter_bank=%d index=%d longer_bank=%d index=%d shorter_size=%d',
                [BodyRefs[L].BankIndex, BodyRefs[L].BodyIndex,
                 BodyRefs[K].BankIndex, BodyRefs[K].BodyIndex,
                 BodyRefs[L].Size]));
          end;
        end;
      end;
  ADest.Add('BodyOneByteExtensionPrefixMatches=' + IntToStr(PrefixMatches));
  ADest.Add('BodyOneByteExtensionSuffixMatches=' + IntToStr(SuffixMatches));
  if BankCount = 0 then
    ADest.Add('Warning=No direct FORM BANK records found under LIST SQLB');
  finally
    FrameTrailingCounts.Free;
    LastByteCounts.Free;
    FirstByteCounts.Free;
    BodySizes.Free;
  end;
end;

end.
 + IntToHex(V, 2);
        end;
      if DistinctCount > 1 then
        ADest.Add(Format('BODY_POSITION size=%d offset=%d distinct=%d values=%s',
          [AStats[G].BodySize, P, DistinctCount, Values]));
    end;
  end;
end;

function ReadByteAt(AStream: TStream; AOffset: Int64): Byte;
var
  SavePos: Int64;
begin
  SavePos := AStream.Position;
  try
    AStream.Position := AOffset;
    AStream.ReadBuffer(Result, 1);
  finally
    AStream.Position := SavePos;
  end;
end;

function BodyRangesEqual(AStream: TStream; AOffset1, AOffset2,
  ASize: Int64): Boolean;
var
  SavePos, Remaining, Count: Int64;
  Buffer1, Buffer2: array[0..4095] of Byte;
begin
  Result := False;
  if ASize < 0 then Exit;
  if not IsRangeValid(AOffset1, ASize, AStream.Size) or
     not IsRangeValid(AOffset2, ASize, AStream.Size) then Exit;
  SavePos := AStream.Position;
  try
    Remaining := ASize;
    while Remaining > 0 do
    begin
      Count := Remaining;
      if Count > SizeOf(Buffer1) then Count := SizeOf(Buffer1);
      AStream.Position := AOffset1 + (ASize - Remaining);
      AStream.ReadBuffer(Buffer1, Count);
      AStream.Position := AOffset2 + (ASize - Remaining);
      AStream.ReadBuffer(Buffer2, Count);
      if not CompareMem(@Buffer1[0], @Buffer2[0], Count) then Exit;
      Dec(Remaining, Count);
    end;
    Result := True;
  finally
    AStream.Position := SavePos;
  end;
end;

function BodyRangeSHA256(AStream: TStream; AOffset, ASize: Int64): string;
var
  Temp: TMemoryStream;
begin
  if not IsRangeValid(AOffset, ASize, AStream.Size) then
    raise Exception.Create('Invalid BODY range while calculating SHA-256');
  Temp := TMemoryStream.Create;
  try
    AStream.Position := AOffset;
    if ASize > 0 then Temp.CopyFrom(AStream, ASize);
    Temp.Position := 0;
    Result := SHA256StreamHex(Temp);
  finally
    Temp.Free;
  end;
end;

procedure AddBodyRef(AStream: TStream; var ARefs: TSQLBBodyRefs;
  ABank, ABody: Integer; AOffset, ASize: Int64);
var
  N: Integer;
begin
  N := Length(ARefs);
  SetLength(ARefs, N + 1);
  ARefs[N].BankIndex := ABank;
  ARefs[N].BodyIndex := ABody;
  ARefs[N].Offset := AOffset;
  ARefs[N].Size := ASize;
  ARefs[N].SHA256 := BodyRangeSHA256(AStream, AOffset, ASize);
end;

procedure AddByteHistogram(AList: TStrings; ASize: Int64; AValue: Byte);
var
  Key: string;
  N: Integer;
begin
  Key := IntToStr(ASize) + ':' + IntToHex(AValue, 2);
  N := AList.IndexOfName(Key);
  if N < 0 then
    AList.Add(Key + '=1')
  else
    AList.ValueFromIndex[N] := IntToStr(StrToInt(AList.ValueFromIndex[N]) + 1);
end;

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
  BodyRefs: TSQLBBodyRefs;
  BodySizes, FirstByteCounts, LastByteCounts: TStringList;
  K, L, DuplicatePairs, PrefixMatches, SuffixMatches: Integer;
  SizeKey: string;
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
  SetLength(BodyRefs, 0);
  BodySizes := TStringList.Create;
  FirstByteCounts := TStringList.Create;
  LastByteCounts := TStringList.Create;
  BodySizes.Sorted := False;
  FirstByteCounts.Sorted := False;
  LastByteCounts.Sorted := False;
  try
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
          AddBodyRef(AStream, BodyRefs, BankIndex, BodyIndex,
            Chunks[J].DataOffset, Chunks[J].DataSize);
          if Chunks[J].DataSize > 0 then
          begin
            AddByteHistogram(FirstByteCounts, Chunks[J].DataSize,
              ReadByteAt(AStream, Chunks[J].DataOffset));
            AddByteHistogram(LastByteCounts, Chunks[J].DataSize,
              ReadByteAt(AStream, Chunks[J].DataOffset +
                Chunks[J].DataSize - 1));
          end;
          SizeKey := IntToStr(Chunks[J].DataSize);
          K := BodySizes.IndexOfName(SizeKey);
          if K < 0 then BodySizes.Add(SizeKey + '=1')
          else BodySizes.ValueFromIndex[K] := IntToStr(StrToInt(BodySizes.ValueFromIndex[K]) + 1);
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
  for K := 0 to BodySizes.Count - 1 do
    ADest.Add('BODY_SIZE bytes=' + BodySizes.Names[K] +
      ' count=' + BodySizes.ValueFromIndex[K]);
  { First/last byte histograms are grouped by payload length. Empty BODY
    records are omitted because they have no boundary bytes. }
  for K := 0 to FirstByteCounts.Count - 1 do
    ADest.Add(Format('BODY_FIRST_BYTE size=%s value=$%s count=%s',
      [Copy(FirstByteCounts.Names[K], 1,
        Pos(':', FirstByteCounts.Names[K]) - 1),
       Copy(FirstByteCounts.Names[K], Pos(':', FirstByteCounts.Names[K]) + 1,
        MaxInt), FirstByteCounts.ValueFromIndex[K]]));
  for K := 0 to LastByteCounts.Count - 1 do
    ADest.Add(Format('BODY_LAST_BYTE size=%s value=$%s count=%s',
      [Copy(LastByteCounts.Names[K], 1,
        Pos(':', LastByteCounts.Names[K]) - 1),
       Copy(LastByteCounts.Names[K], Pos(':', LastByteCounts.Names[K]) + 1,
        MaxInt), LastByteCounts.ValueFromIndex[K]]));
  DuplicatePairs := 0;
  PrefixMatches := 0;
  SuffixMatches := 0;
  for K := 0 to High(BodyRefs) - 1 do
    for L := K + 1 to High(BodyRefs) do
      if (BodyRefs[K].Size = BodyRefs[L].Size) and
         (BodyRefs[K].SHA256 = BodyRefs[L].SHA256) and
         BodyRangesEqual(AStream, BodyRefs[K].Offset, BodyRefs[L].Offset,
           BodyRefs[K].Size) then
      begin
        Inc(DuplicatePairs);
        ADest.Add(Format('BODY_DUPLICATE bank=%d index=%d matches_bank=%d index=%d size=%d',
          [BodyRefs[L].BankIndex, BodyRefs[L].BodyIndex,
           BodyRefs[K].BankIndex, BodyRefs[K].BodyIndex, BodyRefs[K].Size]));
      end;
  ADest.Add('BodyDuplicatePairs=' + IntToStr(DuplicatePairs));
  { Compare records whose lengths differ by exactly one byte. This tests
    whether the longer record is simply a one-byte extension of the shorter
    record, without assigning meaning to that extra byte. }
  for K := 0 to High(BodyRefs) - 1 do
    for L := K + 1 to High(BodyRefs) do
      if Abs(BodyRefs[K].Size - BodyRefs[L].Size) = 1 then
      begin
        if BodyRefs[K].Size < BodyRefs[L].Size then
        begin
          if BodyRangesEqual(AStream, BodyRefs[K].Offset,
            BodyRefs[L].Offset, BodyRefs[K].Size) then
          begin
            Inc(PrefixMatches);
            if PrefixMatches <= 50 then
              ADest.Add(Format('BODY_PREFIX_MATCH shorter_bank=%d index=%d longer_bank=%d index=%d shorter_size=%d extra_length=1 extra_value=$%.2x',
                [BodyRefs[K].BankIndex, BodyRefs[K].BodyIndex,
                 BodyRefs[L].BankIndex, BodyRefs[L].BodyIndex,
                 BodyRefs[K].Size, ReadByteAt(AStream, BodyRefs[L].Offset + BodyRefs[K].Size)]));
          end;
          if BodyRangesEqual(AStream, BodyRefs[K].Offset,
            BodyRefs[L].Offset + 1, BodyRefs[K].Size) then
          begin
            Inc(SuffixMatches);
            if SuffixMatches <= 50 then
              ADest.Add(Format('BODY_SUFFIX_MATCH shorter_bank=%d index=%d longer_bank=%d index=%d shorter_size=%d',
                [BodyRefs[K].BankIndex, BodyRefs[K].BodyIndex,
                 BodyRefs[L].BankIndex, BodyRefs[L].BodyIndex,
                 BodyRefs[K].Size]));
          end;
        end
        else
        begin
          if BodyRangesEqual(AStream, BodyRefs[L].Offset,
            BodyRefs[K].Offset, BodyRefs[L].Size) then
          begin
            Inc(PrefixMatches);
            if PrefixMatches <= 50 then
              ADest.Add(Format('BODY_PREFIX_MATCH shorter_bank=%d index=%d longer_bank=%d index=%d shorter_size=%d extra_length=1 extra_value=$%.2x',
                [BodyRefs[L].BankIndex, BodyRefs[L].BodyIndex,
                 BodyRefs[K].BankIndex, BodyRefs[K].BodyIndex,
                 BodyRefs[L].Size, ReadByteAt(AStream, BodyRefs[K].Offset + BodyRefs[L].Size)]));
          end;
          if BodyRangesEqual(AStream, BodyRefs[L].Offset,
            BodyRefs[K].Offset + 1, BodyRefs[L].Size) then
          begin
            Inc(SuffixMatches);
            if SuffixMatches <= 50 then
              ADest.Add(Format('BODY_SUFFIX_MATCH shorter_bank=%d index=%d longer_bank=%d index=%d shorter_size=%d',
                [BodyRefs[L].BankIndex, BodyRefs[L].BodyIndex,
                 BodyRefs[K].BankIndex, BodyRefs[K].BodyIndex,
                 BodyRefs[L].Size]));
          end;
        end;
      end;
  ADest.Add('BodyOneByteExtensionPrefixMatches=' + IntToStr(PrefixMatches));
  ADest.Add('BodyOneByteExtensionSuffixMatches=' + IntToStr(SuffixMatches));
  if BankCount = 0 then
    ADest.Add('Warning=No direct FORM BANK records found under LIST SQLB');
  finally
    LastByteCounts.Free;
    FirstByteCounts.Free;
    BodySizes.Free;
  end;
end;

end.
