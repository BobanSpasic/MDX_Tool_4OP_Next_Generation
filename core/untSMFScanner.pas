unit untSMFScanner;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

type
  TSMFInfo = record
    IsStandardMIDI: Boolean;
    HeaderOffset: Int64;
    FormatType: Word;
    TrackCount: Word;
    Division: Word;
    Warning: string;
  end;

  TSMFSysExEvent = record
    TrackIndex: Integer;
    Offset: Int64;
    DataOffset: Int64;
    DataLength: Int64;
    StatusByte: Byte;
    Terminated: Boolean;
    SevenBitData: Boolean;
  end;
  TSMFSysExEvents = array of TSMFSysExEvent;

procedure ScanStandardMIDI(AStream: TStream; out AInfo: TSMFInfo;
  out AEvents: TSMFSysExEvents);

implementation

function ReadByteAt(AStream: TStream; APos, AEnd: Int64;
  out B: Byte): Boolean;
begin
  Result := False;
  if (APos < 0) or (APos >= AEnd) or (APos >= AStream.Size) then Exit;
  AStream.Position := APos;
  Result := AStream.Read(B, 1) = 1;
end;

function ReadBE16(AStream: TStream; APos, AEnd: Int64;
  out V: Word): Boolean;
var B0, B1: Byte;
begin
  Result := ReadByteAt(AStream, APos, AEnd, B0) and
    ReadByteAt(AStream, APos + 1, AEnd, B1);
  if Result then V := (Word(B0) shl 8) or B1 else V := 0;
end;

function ReadBE32(AStream: TStream; APos, AEnd: Int64;
  out V: LongWord): Boolean;
var B: array[0..3] of Byte;
begin
  Result := False;
  V := 0;
  if not ReadByteAt(AStream, APos, AEnd, B[0]) then Exit;
  if not ReadByteAt(AStream, APos + 1, AEnd, B[1]) then Exit;
  if not ReadByteAt(AStream, APos + 2, AEnd, B[2]) then Exit;
  if not ReadByteAt(AStream, APos + 3, AEnd, B[3]) then Exit;
  V := (LongWord(B[0]) shl 24) or (LongWord(B[1]) shl 16) or
    (LongWord(B[2]) shl 8) or LongWord(B[3]);
  Result := True;
end;

function ReadVLQ(AStream: TStream; var APos: Int64; AEnd: Int64;
  out AValue: LongWord; out ABytes: Integer): Boolean;
var B: Byte;
begin
  Result := False;
  AValue := 0;
  ABytes := 0;
  while ABytes < 4 do
  begin
    if not ReadByteAt(AStream, APos, AEnd, B) then Exit;
    Inc(APos);
    Inc(ABytes);
    AValue := (AValue shl 7) or (B and $7F);
    if (B and $80) = 0 then Exit(True);
  end;
end;

function ChannelDataLength(AStatus: Byte): Integer;
begin
  case AStatus and $F0 of
    $C0, $D0: Result := 1;
    $80, $90, $A0, $B0, $E0: Result := 2;
  else
    Result := -1;
  end;
end;

procedure AddEvent(var AEvents: TSMFSysExEvents; const AEvent: TSMFSysExEvent);
var N: SizeInt;
begin
  N := Length(AEvents);
  SetLength(AEvents, N + 1);
  AEvents[N] := AEvent;
end;

function ParseTrack(AStream: TStream; AStart, AEnd: Int64;
  ATrackIndex: Integer; var AEvents: TSMFSysExEvents): Boolean;
var
  P, StatusOffset, DataOffset: Int64;
  Delta, EventLength: LongWord;
  VLQBytes, DataCount: Integer;
  I: Int64;
  B, Status, RunningStatus: Byte;
  E: TSMFSysExEvent;
begin
  Result := False;
  P := AStart;
  RunningStatus := 0;
  while P < AEnd do
  begin
    if not ReadVLQ(AStream, P, AEnd, Delta, VLQBytes) then Exit;
    if not ReadByteAt(AStream, P, AEnd, B) then Exit;
    StatusOffset := P;
    if B >= $80 then
    begin
      Status := B;
      Inc(P);
      if (Status >= $80) and (Status <= $EF) then RunningStatus := Status
      else if (Status <> $F0) and (Status <> $F7) then RunningStatus := 0;
    end
    else
    begin
      if RunningStatus = 0 then Exit;
      Status := RunningStatus;
    end;

    if Status = $FF then
    begin
      if not ReadByteAt(AStream, P, AEnd, B) then Exit;
      Inc(P);
      if not ReadVLQ(AStream, P, AEnd, EventLength, VLQBytes) then Exit;
      if P > AEnd - Int64(EventLength) then Exit;
      Inc(P, EventLength);
      Continue;
    end;

    if (Status = $F0) or (Status = $F7) then
    begin
      RunningStatus := 0;
      if not ReadVLQ(AStream, P, AEnd, EventLength, VLQBytes) then Exit;
      DataOffset := P;
      if P > AEnd - Int64(EventLength) then Exit;
      E.TrackIndex := ATrackIndex;
      E.Offset := StatusOffset;
      E.DataOffset := DataOffset;
      E.DataLength := EventLength;
      E.StatusByte := Status;
      E.Terminated := False;
      E.SevenBitData := True;
      for I := 0 to Int64(EventLength) - 1 do
      begin
        if not ReadByteAt(AStream, DataOffset + I, AEnd, B) then Exit;
        if B = $F7 then
          if I = Int64(EventLength) - 1 then E.Terminated := True;
        if B >= $80 then
          if not ((I = Integer(EventLength) - 1) and (B = $F7)) then
            E.SevenBitData := False;
      end;
      AddEvent(AEvents, E);
      Inc(P, EventLength);
      Continue;
    end;

    if (Status >= $80) and (Status <= $EF) then
      DataCount := ChannelDataLength(Status)
    else
    begin
      case Status of
        $F1, $F3: DataCount := 1;
        $F2: DataCount := 2;
        $F6, $F8, $FA, $FB, $FC, $FE: DataCount := 0;
      else
        Exit;
      end;
      RunningStatus := 0;
    end;
    if DataCount < 0 then Exit;
    for I := 1 to DataCount do
    begin
      if not ReadByteAt(AStream, P, AEnd, B) or (B >= $80) then Exit;
      Inc(P);
    end;
  end;
  Result := P = AEnd;
end;

procedure ScanStandardMIDI(AStream: TStream; out AInfo: TSMFInfo;
  out AEvents: TSMFSysExEvents);
var
  P, HeaderData, TrackPos, TrackEnd: Int64;
  ID: array[0..3] of AnsiChar;
  HeaderLength, TrackLength: LongWord;
  TrackIndex: Integer;
begin
  AInfo.IsStandardMIDI := False;
  AInfo.HeaderOffset := -1;
  AInfo.FormatType := 0;
  AInfo.TrackCount := 0;
  AInfo.Division := 0;
  AInfo.Warning := '';
  SetLength(AEvents, 0);
  if AStream.Size < 14 then Exit;

  P := 0;
  while P <= AStream.Size - 14 do
  begin
    AStream.Position := P;
    if AStream.Read(ID, 4) <> 4 then Exit;
    if (ID[0] = 'M') and (ID[1] = 'T') and
       (ID[2] = 'h') and (ID[3] = 'd') then Break;
    Inc(P);
  end;
  if P > AStream.Size - 14 then Exit;

  if not ReadBE32(AStream, P + 4, AStream.Size, HeaderLength) then Exit;
  if (HeaderLength < 6) or (P > AStream.Size - 8 - HeaderLength) then
  begin
    AInfo.Warning := 'MThd header length is invalid or truncated';
    Exit;
  end;
  HeaderData := P + 8;
  if not ReadBE16(AStream, HeaderData, AStream.Size, AInfo.FormatType) or
     not ReadBE16(AStream, HeaderData + 2, AStream.Size, AInfo.TrackCount) or
     not ReadBE16(AStream, HeaderData + 4, AStream.Size, AInfo.Division) then
  begin
    AInfo.Warning := 'Unable to read MThd fields';
    Exit;
  end;
  if (AInfo.FormatType > 2) or (AInfo.TrackCount = 0) then
  begin
    AInfo.Warning := 'Unsupported SMF format or zero tracks';
    Exit;
  end;

  AInfo.IsStandardMIDI := True;
  AInfo.HeaderOffset := P;
  TrackPos := HeaderData + HeaderLength;
  for TrackIndex := 0 to AInfo.TrackCount - 1 do
  begin
    if TrackPos > AStream.Size - 8 then
    begin
      AInfo.Warning := 'Missing MTrk header';
      Exit;
    end;
    AStream.Position := TrackPos;
    if AStream.Read(ID, 4) <> 4 then Exit;
    if (ID[0] <> 'M') or (ID[1] <> 'T') or
       (ID[2] <> 'r') or (ID[3] <> 'k') then
    begin
      AInfo.Warning := 'Expected MTrk chunk';
      Exit;
    end;
    if not ReadBE32(AStream, TrackPos + 4, AStream.Size, TrackLength) then Exit;
    TrackPos := TrackPos + 8;
    if (TrackLength > LongWord(High(Int64))) or
       (TrackPos > AStream.Size - Int64(TrackLength)) then
    begin
      AInfo.Warning := 'MTrk chunk extends beyond file boundary';
      Exit;
    end;
    TrackEnd := TrackPos + Int64(TrackLength);
    if not ParseTrack(AStream, TrackPos, TrackEnd, TrackIndex + 1, AEvents) then
    begin
      AInfo.Warning := Format('Malformed MIDI event stream in track %d', [TrackIndex + 1]);
      Exit;
    end;
    TrackPos := TrackEnd;
  end;
end;

end.
