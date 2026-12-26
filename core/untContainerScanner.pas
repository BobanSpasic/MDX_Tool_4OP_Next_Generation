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

function IsContainerID(const S: AnsiString): Boolean;
begin
  Result := (S = 'FORM') or (S = 'LIST') or (S = 'CAT ') or (S = 'RIFF');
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
    if (RawSize and 1) <> 0 then Inc(NextPos);
    if NextPos <= P then Break;
    P := NextPos;
  end;
end;

procedure ScanChunkContainers(AStream: TStream; out AChunks: TContainerChunks;
  AMaxDepth: Integer);
var
  ID: AnsiString;
  BigEndian: Boolean;
  RootSize: QWord;
  RootEnd: Int64;
  Root: TContainerChunk;
begin
  SetLength(AChunks, 0);
  if AStream.Size < 12 then Exit;
  if not ReadFourCC(AStream, 0, ID) then Exit;
  BigEndian := ID <> 'RIFF';
  if not IsContainerID(ID) then Exit;
  if not ReadU32(AStream, 4, BigEndian, RootSize) then Exit;
  if (RootSize < 4) or (RootSize > QWord(High(Int64)-8)) then Exit;
  RootEnd := 8 + Int64(RootSize);
  if RootEnd > AStream.Size then Exit;
  Root.ID := ID; Root.Offset := 0; Root.DataOffset := 8;
  Root.DataSize := Int64(RootSize); Root.ParentIndex := -1;
  Root.Depth := 0; Root.BigEndianSize := BigEndian;
  Root.IsContainer := True; Root.Warning := '';
  AddChunk(AChunks, Root);
  Walk(AStream, 12, RootEnd, 0, 1, AMaxDepth, BigEndian, AChunks);
end;

end.
