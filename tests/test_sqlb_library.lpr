program test_sqlb_library;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untMQSQLBLibrary;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then raise Exception.Create('FAIL: ' + AMessage);
end;

procedure PutBE32(S: TStream; V: LongWord);
begin
  S.WriteByte((V shr 24) and $FF);
  S.WriteByte((V shr 16) and $FF);
  S.WriteByte((V shr 8) and $FF);
  S.WriteByte(V and $FF);
end;

procedure PatchBE32(S: TMemoryStream; AOffset: Int64; V: LongWord);
var
  SavePos: Int64;
begin
  SavePos := S.Position;
  S.Position := AOffset;
  PutBE32(S, V);
  S.Position := SavePos;
end;

procedure PutID(S: TStream; const ID: AnsiString);
begin
  S.WriteBuffer(ID[1], 4);
end;

procedure PutChunk(S: TStream; const ID: AnsiString; const Data: array of Byte);
var
  I: Integer;
begin
  PutID(S, ID);
  PutBE32(S, Length(Data));
  for I := 0 to High(Data) do S.WriteByte(Data[I]);
end;

function ReadFileBytes(const AFileName: string): TBytes;
var
  S: TFileStream;
begin
  Result := nil;
  S := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Result, S.Size);
    if S.Size > 0 then S.ReadBuffer(Result[0], S.Size);
  finally
    S.Free;
  end;
end;

var
  S: TMemoryStream;
  Report: TStringList;
  BankStart, RootStart: Int64;
  OutputDir: string;
  B: TBytes;
begin
  S := TMemoryStream.Create;
  Report := TStringList.Create;
  try
    PutID(S, 'LIST');
    PutBE32(S, 0); // patched below
    PutID(S, 'SQLB');
    PutChunk(S, 'PROP', [$50, $52]);

    BankStart := S.Position;
    PutID(S, 'FORM');
    PutBE32(S, 0); // patched below
    PutID(S, 'BANK');
    PutChunk(S, 'SHDR', [$01]);
    PutChunk(S, 'BODY', [$F0, $43, $F7]);
    PutChunk(S, 'BODY', [$11, $22]);
    PutChunk(S, 'BODY', [$F0, $43, $F7]); // exact duplicate of BODY 0
    PutChunk(S, 'BODY', [$F0, $43, $F7, $00]); // one-byte extension
    PutChunk(S, 'BODY', [$F0, $44, $F7]); // varies at byte position 1
    PatchBE32(S, BankStart + 4, S.Position - BankStart - 8);

    RootStart := S.Position;
    PatchBE32(S, 4, RootStart - 8);

    OutputDir := IncludeTrailingPathDelimiter(GetTempDir(False)) +
      'mq_sqlb_extractor_test';
    ExtractSQLBLibrary(S, OutputDir, Report);

    Check(Pos('PropertyRecords=1', Report.Text) > 0,
      'one library property record');
    Check(Pos('BankRecords=1', Report.Text) > 0,
      'one bank record');
    Check(Pos('BodyPayloads=5', Report.Text) > 0,
      'three BODY payloads');
    Check(Pos('BodyTotalBytes=15', Report.Text) > 0,
      'aggregate BODY byte count');
    Check(Pos('BODY_SIZE bytes=3 count=3', Report.Text) > 0,
      'BODY size histogram');
    Check(Pos('BODY_FIRST_BYTE size=3 value=$F0 count=3', Report.Text) > 0,
      'first-byte histogram grouped by payload size');
    Check(Pos('BODY_FIRST_BYTE size=2 value=$11 count=1', Report.Text) > 0,
      'first byte of non-SysEx payload counted');
    Check(Pos('BODY_LAST_BYTE size=3 value=$F7 count=3', Report.Text) > 0,
      'last-byte histogram grouped by payload size');
    Check(Pos('BODY_LAST_BYTE size=4 value=$00 count=1', Report.Text) > 0,
      'one-byte extension value appears in last-byte histogram');
    Check(Pos('BODY_POSITION_VARIABILITY size=3 records=3 positions=3 invariant=2 variable=1', Report.Text) > 0,
      'position variability summary identifies two invariant and one variable byte positions');
    Check(Pos('BODY_POSITION size=3 offset=1 distinct=2 values=$43,$44', Report.Text) > 0,
      'variable byte position reports its observed values');
    Check(Pos('BODY_POSITION_FIXED size=3 offset=0 value=$F0', Report.Text) > 0,
      'invariant first byte is reported');
    Check(Pos('BODY_POSITION_FIXED size=3 offset=2 value=$F7', Report.Text) > 0,
      'invariant final byte is reported');
    Check(Pos('BODY_DUPLICATE bank=0 index=2 matches_bank=0 index=0 size=3', Report.Text) > 0,
      'exact duplicate BODY payload reported');
    Check(Pos('BodyDuplicatePairs=1', Report.Text) > 0,
      'exact duplicate pair count');
    Check(Pos('BodyOneByteExtensionPrefixMatches=2', Report.Text) > 0,
      'one-byte extension prefix relationship');
    Check(Pos('BodyOneByteExtensionSuffixMatches=0', Report.Text) > 0,
      'no suffix-only relationship');
    Check(Pos('BodiesWithCompleteSysEx=4', Report.Text) > 0,
      'aggregate count of BODYs containing complete SysEx');
    Check(Pos('BodiesWithoutCompleteSysEx=1', Report.Text) > 0,
      'aggregate count of BODYs without complete SysEx');
    Check(Pos('CompleteSysExFrames=4', Report.Text) > 0,
      'aggregate complete SysEx frame count');
    Check(Pos('SevenBitCompleteSysExFrames=4', Report.Text) > 0,
      'aggregate seven-bit frame count');
    Check(Pos('BODY_ANALYSIS bank=0 index=0 complete_sysex=1 seven_bit_complete=1 incomplete_f0=0', Report.Text) > 0,
      'complete seven-bit SysEx frame recognized');
    Check(Pos('BODY_ANALYSIS bank=0 index=1 complete_sysex=0 seven_bit_complete=0 incomplete_f0=0', Report.Text) > 0,
      'non-SysEx BODY classified without modification');
    Check(Pos('BODY_FRAME_BOUNDARY bank=0 index=0 size=3 last_f7_offset=2 trailing_bytes=0', Report.Text) > 0,
      'complete frame terminator offset is reported');
    Check(Pos('BODY_FRAME_BOUNDARY bank=0 index=3 size=4 last_f7_offset=2 trailing_bytes=1', Report.Text) > 0,
      'trailing byte after complete frame is reported');
    Check(Pos('BODY_FRAME_TRAILING size=3 trailing=0 count=3', Report.Text) > 0,
      'frame trailing-byte histogram counts records without suffix bytes');
    Check(Pos('BODY_FRAME_TRAILING size=4 trailing=1 count=1', Report.Text) > 0,
      'frame trailing-byte histogram counts one-byte suffix');

    Check(FileExists(OutputDir + PathDelim + 'properties' + PathDelim +
      'prop_0000.bin'), 'PROP record preserved');
    Check(FileExists(OutputDir + PathDelim + 'banks' + PathDelim +
      'bank_0000' + PathDelim + 'bank_record.form'),
      'complete FORM BANK record preserved');

    Check(Pos('BODY_FRAME_CANDIDATE bank=0 index=3 frame=0 offset=0 size=3 file="banks/bank_0000/frames/body_0003_frame_0000.bin"', Report.Text) > 0,
      'complete frame exported separately without its trailing byte');

    B := ReadFileBytes(OutputDir + PathDelim + 'banks' + PathDelim +
      'bank_0000' + PathDelim + 'frames' + PathDelim +
      'body_0003_frame_0000.bin');
    Check((Length(B) = 3) and (B[0] = $F0) and (B[1] = $43) and
      (B[2] = $F7), 'extracted frame contains only F0 through F7');

    B := ReadFileBytes(OutputDir + PathDelim + 'banks' + PathDelim +
      'bank_0000' + PathDelim + 'body_0000.bin');
    Check((Length(B) = 3) and (B[0] = $F0) and (B[1] = $43) and
      (B[2] = $F7), 'first BODY extracted byte-for-byte');

    B := ReadFileBytes(OutputDir + PathDelim + 'banks' + PathDelim +
      'bank_0000' + PathDelim + 'body_0001.bin');
    Check((Length(B) = 2) and (B[0] = $11) and (B[1] = $22),
      'second BODY extracted byte-for-byte');

    B := ReadFileBytes(OutputDir + PathDelim + 'banks' + PathDelim +
      'bank_0000' + PathDelim + 'body_0002.bin');
    Check((Length(B) = 3) and (B[0] = $F0) and (B[1] = $43) and
      (B[2] = $F7), 'duplicate BODY extracted byte-for-byte');

    Check(Pos('BODY_PREFIX_MATCH shorter_bank=0 index=0 longer_bank=0 index=3 shorter_size=3 extra_length=1 extra_value=$00', Report.Text) > 0,
      'prefix match details include both BODY locations');

    WriteLn('All SQLB library extraction tests passed.');
  finally
    Report.Free;
    S.Free;
  end;
end.
