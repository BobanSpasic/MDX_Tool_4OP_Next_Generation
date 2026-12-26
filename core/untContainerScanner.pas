unit untContainerScanner;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

type
  TContainerChunk = record
    ID: AnsiString;
    Offset: Int64;
    DataOffset: Int64;
    DataSize: Int64;
    ParentIndex: Integer;
    Depth: Integer;
    BigEndianSize: Boolean;
    IsContainer: Boolean;
    Warning: string;
  end;
  TContainerChunks = array of TContainerChunk;

procedure ScanChunkContainers(AStream: TStream; out AChunks: TContainerChunks;
  AMaxDepth: Integer = 16);

implementation

uses untBinaryUtils;

function ReadU32(AStream: TStream; AOffset: Int64; ABigEndian: Boolean;
  out AValue: QWord): Boolean;
var
  B: array[0..3] of Byte;
begin
  Result := False;
  AValue := 0;
  if not IsRangeValid(AOffset, 4, AStream.Size) then Exit;
  AStream.Position := AOffset;
  if AStream.Read(B, 4) <> 4 then Exit;
  if ABigEndian then
    AValue := (QWord(B[0]) shl 24) or (QWord(B[1]) shl 16) or
      (QWord(B[2]) shl 8) or QWord(B[3])
  else
    AValue := (QWord(B[3]) shl 24) or (QWord(B[2]) shl 16) or
      (QWord(B[1]) shl 8) or QWord(B[0]);
  Result := True;
end;

function IsPlausibleChunkHeader(AStream: TStream; AOffset, AEnd: Int64;
  ABigEndian: Boolean): Boolean;
var
  ID: AnsiString;
  RawSize: QWord;
  I: Integer;
begin
  Result := False;
  if not IsRangeValid(AOffset, 8, AEnd) then Exit;
  if not ReadFourCC(AStream, AOffset, ID) then Exit;
  if Length(ID) <> 4 then Exit;
  for I := 1 to 4 do
    if (Ord(ID[I]) < $20) or (Ord(ID[I]) > $7E) then Exit;
  if not ReadU32(AStream, AOffset + 4, ABigEndian, RawSize) then Exit;
  if RawSize > QWord(High(Int64)) then Exit;
  Result := IsRangeValid(AOffset + 8, Int64(RawSize), AEnd);
end;

function ReadByteAt(AStream: TStream; AOffset: Int64; out AValue: Byte): Boolean;
begin
  Result := False;
  AValue := 0;
  if not IsRangeValid(AOffset, 1, AStream.Size) then Exit;
  AStream.Position := AOffset;
  Result := AStream.Read(AValue, 1) = 1;
end;

function IsContainerID(const S: AnsiString): Boolean;
begin
  Result := (S = 'FORM') or (S = 'LIST') or (S = 'CAT ') or
    (S = 'RIFF') or (S = 'RIFX');
end;

procedure AddChunk(var AChunks: TContainerChunks; const AChunk: TContainerChunk);
var N: SizeInt;
begin
  N := Length(AChunks);
  SetLength(AChunks, N + 1);
  AChunks[N] := AChunk;
end;

procedure Walk(AStream: TStream; AStart, AEnd: Int64; AParent, ADepth,
  AMaxDepth: Integer; ABigEndian: Boolean; var AChunks: TContainerChunks);
var
  P, HeaderEnd, DataEnd, ChildStart, NextPos: Int64;
  ID: AnsiString;
  RawSize: QWord;
  C: TContainerChunk;
  ChildBigEndian: Boolean;
  UnpaddedValid, PaddedValid: Boolean;
  PadByte: Byte;
begin
  if ADepth > AMaxDepth then Exit;
  P := AStart;
  while (P <= AEnd - 8) do
  begin
    if not ReadFourCC(AStream, P, ID) then Break;
    if not ReadU32(AStream, P + 4, ABigEndian, RawSize) then Break;
    HeaderEnd := P + 8;
    if RawSize > QWord(High(Int64)) then Break;
    if not IsRangeValid(HeaderEnd, Int64(RawSize), AEnd) then
    begin
      C.ID := ID; C.Offset := P; C.DataOffset := HeaderEnd;
      C.DataSize := 0; C.ParentIndex := AParent; C.Depth := ADepth;
      C.BigEndianSize := ABigEndian; C.IsContainer := IsContainerID(ID);
      C.Warning := 'Declared chunk size exceeds parent boundary';
      AddChunk(AChunks, C);
      Break;
    end;
    DataEnd := HeaderEnd + Int64(RawSize);
    C.ID := ID; C.Offset := P; C.DataOffset := HeaderEnd;
    C.DataSize := Int64(RawSize); C.ParentIndex := AParent;
    C.Depth := ADepth; C.BigEndianSize := ABigEndian;
    C.IsContainer := IsContainerID(ID); C.Warning := '';
    AddChunk(AChunks, C);
    if C.IsContainer and (RawSize >= 4) and (ADepth < AMaxDepth) then
    begin
      ChildStart := HeaderEnd + 4;
      ChildBigEndian := ABigEndian;
      if ID = 'RIFF' then ChildBigEndian := False
      else if ID = 'FORM' then ChildBigEndian := True;
      Walk(AStream, ChildStart, DataEnd, Length(AChunks)-1, ADepth+1,
        AMaxDepth, ChildBigEndian, AChunks);
    end;
    NextPos := DataEnd;
    if (RawSize and 1) <> 0 then
    begin
      // IFF conventionally pads odd chunks to an even boundary. Some legacy
      // Sound Quest library records do not. Prefer the boundary that yields
      // a structurally valid next chunk instead of assuming either variant.
      UnpaddedValid := IsPlausibleChunkHeader(AStream, DataEnd, AEnd, ABigEndian);
      PaddedValid := IsPlausibleChunkHeader(AStream, DataEnd + 1, AEnd, ABigEndian);
      if PaddedValid and not UnpaddedValid then
        NextPos := DataEnd + 1
      else if UnpaddedValid then
      begin
        if PaddedValid and ReadByteAt(AStream, DataEnd, PadByte) and (PadByte = 0) then
          NextPos := DataEnd + 1
        else
          NextPos := DataEnd;
      end
      else if (DataEnd < AEnd) and ReadByteAt(AStream, DataEnd, PadByte) and
              (PadByte = 0) then
        NextPos := DataEnd + 1;
    end;
    if NextPos <= P then Break;
    P := NextPos;
  end;
end;

function FindChunkAtOffset(const AChunks: TContainerChunks;
  AOffset: Int64): Integer;
var I: Integer;
begin
  Result := -1;
  for I := 0 to High(AChunks) do
    if AChunks[I].Offset = AOffset then Exit(I);
end;

function FindContainingChunk(const AChunks: TContainerChunks;
  AOffset: Int64): Integer;
var I: Integer;
begin
  Result := -1;
  for I := 0 to High(AChunks) do
    if (AOffset >= AChunks[I].DataOffset) and
       (AOffset < AChunks[I].DataOffset + AChunks[I].DataSize) then
      Result := I;
end;

procedure ScanChunkContainers(AStream: TStream; out AChunks: TContainerChunks;
  AMaxDepth: Integer);
var
  ID: AnsiString;
  BigEndian: Boolean;
  RootSize: QWord;
  RootEnd, P: Int64;
  Root: TContainerChunk;
  ParentIndex, RootIndex, Depth: Integer;
begin
  SetLength(AChunks, 0);
  if AStream.Size < 8 then Exit;

  // First inspect a conventional file-level IFF/RIFF container.
  if ReadFourCC(AStream, 0, ID) and IsContainerID(ID) then
  begin
    BigEndian := (ID <> 'RIFF');
    if ReadU32(AStream, 4, BigEndian, RootSize) and
       (RootSize >= 4) and (RootSize <= QWord(High(Int64)-8)) then
    begin
      RootEnd := 8 + Int64(RootSize);
      if RootEnd <= AStream.Size then
      begin
        Root.ID := ID; Root.Offset := 0; Root.DataOffset := 8;
        Root.DataSize := Int64(RootSize); Root.ParentIndex := -1;
        Root.Depth := 0; Root.BigEndianSize := BigEndian;
        Root.IsContainer := True; Root.Warning := '';
        AddChunk(AChunks, Root);
        Walk(AStream, 12, RootEnd, 0, 1, AMaxDepth, BigEndian, AChunks);
      end;
    end;
  end;

  // Some legacy/proprietary wrappers place IFF-like chunks inside a
  // non-IFF header. Probe for structurally bounded FORM/RIFF/BODY chunks.
  // A candidate is evidence of a chunk, not a claim about a MidiQuest version.
  P := 1;
  while P <= AStream.Size - 8 do
  begin
    if ReadFourCC(AStream, P, ID) and
       ((ID = 'FORM') or (ID = 'RIFF') or (ID = 'RIFX') or (ID = 'BODY')) and
       (FindChunkAtOffset(AChunks, P) < 0) then
    begin
      BigEndian := ID <> 'RIFF';
      if ReadU32(AStream, P + 4, BigEndian, RootSize) and
         (RootSize <= QWord(High(Int64)-8)) and
         IsRangeValid(P + 8, Int64(RootSize), AStream.Size) then
      begin
        ParentIndex := FindContainingChunk(AChunks, P);
        Depth := 0;
        if ParentIndex >= 0 then Depth := AChunks[ParentIndex].Depth + 1;
        Root.ID := ID; Root.Offset := P; Root.DataOffset := P + 8;
        Root.DataSize := Int64(RootSize); Root.ParentIndex := ParentIndex;
        Root.Depth := Depth; Root.BigEndianSize := BigEndian;
        Root.IsContainer := (ID = 'FORM') or (ID = 'RIFF') or (ID = 'RIFX');
        Root.Warning := 'Embedded chunk candidate; enclosing layout not identified';
        AddChunk(AChunks, Root);
        RootIndex := High(AChunks);
        if Root.IsContainer and (RootSize >= 4) then
        begin
          RootEnd := P + 8 + Int64(RootSize);
          Walk(AStream, P + 12, RootEnd, RootIndex, Depth + 1,
            AMaxDepth, BigEndian, AChunks);
        end;
      end;
    end;
    Inc(P);
  end;
end;

end.
