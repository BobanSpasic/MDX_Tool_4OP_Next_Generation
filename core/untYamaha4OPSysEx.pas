unit untYamaha4OPSysEx;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils, untSysExScanner;

type
  TYamaha4OPDumpKind = (ydkUnknown, ydkVCED, ydkVMEM, ydkUniversalExtension,
    ydkV50BlockAnnouncement);

  TYamaha4OPParseStatus = (ypsNotYamaha, ypsUnsupported, ypsMalformed,
    ypsValid, ypsChecksumMismatch, ypsInvalid7BitData);

  TYamaha4OPDump = record
    Offset: Int64;
    FrameLength: Int64;
    Channel: Byte;
    FormatByte: Byte;
    DeclaredDataLength: Integer;
    ActualDataLength: Integer;
    Checksum: Byte;
    CalculatedChecksum: Byte;
    Kind: TYamaha4OPDumpKind;
    Status: TYamaha4OPParseStatus;
    ExtensionID: string;
    Detail: string;
  end;
  TYamaha4OPDumps = array of TYamaha4OPDump;

function YamahaChecksum(const AData: array of Byte): Byte;
function ParseYamaha4OPFrame(AStream: TStream; const AFrame: TSysExFrame;
  out ADump: TYamaha4OPDump): Boolean;
procedure ScanYamaha4OP(AStream: TStream; out ADumps: TYamaha4OPDumps;
  AIncludeUnsupported: Boolean = True);

implementation

function YamahaChecksum(const AData: array of Byte): Byte;
var
  I: SizeInt;
  Sum: QWord;
begin
  Sum := 0;
  for I := 0 to High(AData) do
    Inc(Sum, AData[I]);
  Result := Byte((128 - (Sum and $7F)) and $7F);
end;

function ReadByteAt(AStream: TStream; AOffset: Int64; out AValue: Byte): Boolean;
begin
  Result := False;
  if (AOffset < 0) or (AOffset >= AStream.Size) then Exit;
  AStream.Position := AOffset;
  Result := AStream.Read(AValue, 1) = 1;
end;

function ExtensionName(const AID: string): string;
begin
  if AID = 'LM  8976AE' then Result := 'TX81Z ACED'
  else if AID = 'LM  8023AE' then Result := 'DX11 ACED2'
  else if AID = 'LM  8073AE' then Result := 'V50 ACED3'
  else if AID = 'LM  8976PE' then Result := 'DX11 PCED'
  else if AID = 'LM  8073PE' then Result := 'V50 PCED2'
  else if AID = 'LM  8976PM' then Result := 'DX11 PMEM'
  else if AID = 'LM  8073PM' then Result := 'V50 PMEM2'
  else if AID = 'LM  8036EF' then Result := 'YS EFEDS'
  else if AID = 'LM  8054DL' then Result := 'DS55 DELAY'
  else if AID = 'LM  MCRTE0' then Result := 'Microtuning OCT'
  else if AID = 'LM  MCRTE1' then Result := 'Microtuning FULL'
  else Result := 'Unknown Yamaha extension';
end;

function ParseYamaha4OPFrame(AStream: TStream; const AFrame: TSysExFrame;
  out ADump: TYamaha4OPDump): Boolean;
var
  B, MSB, LSB: Byte;
  I: Integer;
  Data: array of Byte;
  IDChars: array[0..9] of AnsiChar;
  ID: string;
  ExpectedFrameLength: Int64;
begin
  ADump.Offset := AFrame.Offset;
  ADump.FrameLength := AFrame.Length;
  ADump.Channel := 0;
  ADump.FormatByte := 0;
  ADump.DeclaredDataLength := 0;
  ADump.ActualDataLength := 0;
  ADump.Checksum := 0;
  ADump.CalculatedChecksum := 0;
  ADump.Kind := ydkUnknown;
  ADump.ExtensionID := '';
  ADump.Detail := '';
  ADump.Status := ypsNotYamaha;
  Result := False;

  if not ReadByteAt(AStream, AFrame.Offset, B) or (B <> $F0) then Exit;
  if not ReadByteAt(AStream, AFrame.Offset + 1, B) or (B <> $43) then Exit;
  Result := True;

  if (not AFrame.Terminated) or (AFrame.Length < 8) then
  begin
    ADump.Status := ypsMalformed;
    ADump.Detail := 'Incomplete or too-short Yamaha SysEx frame';
    Exit;
  end;

  if not ReadByteAt(AStream, AFrame.Offset + 2, B) then
  begin
    ADump.Status := ypsMalformed; Exit;
  end;
  ADump.Channel := B and $0F;
  if (B and $70) <> 0 then
  begin
    ADump.Status := ypsUnsupported;
    ADump.Detail := 'Yamaha sub-status is not a normal dump';
    Exit;
  end;

  if not ReadByteAt(AStream, AFrame.Offset + 3, ADump.FormatByte) or
     not ReadByteAt(AStream, AFrame.Offset + 4, MSB) or
     not ReadByteAt(AStream, AFrame.Offset + 5, LSB) then
  begin
    ADump.Status := ypsMalformed; Exit;
  end;

  // All Yamaha dump header bytes after F0 must be 7-bit data. A malformed
  // length/header must not be interpreted as a very large or wrapped payload.
  if (ADump.FormatByte > $7F) or (MSB > $7F) or (LSB > $7F) then
  begin
    ADump.Status := ypsInvalid7BitData;
    ADump.Detail := 'Yamaha dump header contains a byte outside the 7-bit data range';
    Result := True;
    Exit;
  end;

  ADump.DeclaredDataLength := (Integer(MSB) shl 7) or Integer(LSB);
  ADump.ActualDataLength := AFrame.Length - 8;

  case ADump.FormatByte of
    $03: ADump.Kind := ydkVCED;
    $04: ADump.Kind := ydkVMEM;
    $7E: ADump.Kind := ydkUniversalExtension;
    $10, $24: ADump.Kind := ydkV50BlockAnnouncement;
  else
    ADump.Kind := ydkUnknown;
    ADump.Status := ypsUnsupported;
    ADump.Detail := Format('Yamaha dump format $%.2x is not a 4-OP voice/bank dump',
      [ADump.FormatByte]);
    Exit;
  end;

  if ADump.Kind = ydkV50BlockAnnouncement then
  begin
    ADump.Status := ypsUnsupported;
    ADump.Detail := 'Recognized V50 block announcement; block payload needs its own handler';
    Result := True;
    Exit;
  end;

  if ADump.Kind = ydkUniversalExtension then
  begin
    if ADump.ActualDataLength < 10 then
    begin
      ADump.Status := ypsMalformed;
      ADump.Detail := 'Universal extension is shorter than its 10-byte identifier';
      Result := True;
      Exit;
    end;
    for I := 0 to 9 do
    begin
      if not ReadByteAt(AStream, AFrame.Offset + 6 + I, B) then
      begin
        ADump.Status := ypsMalformed; Exit;
      end;
      IDChars[I] := AnsiChar(B);
    end;
    SetString(ID, PAnsiChar(@IDChars[0]), 10);
    ADump.ExtensionID := ID;
    ADump.Detail := ExtensionName(ID);
  end
  else
  begin
    if (ADump.Kind = ydkVCED) and (ADump.DeclaredDataLength <> 93) then
    begin
      ADump.Status := ypsMalformed;
      ADump.Detail := 'VCED dump must declare 93 data bytes';
      Result := True;
      Exit;
    end;
    if (ADump.Kind = ydkVMEM) and (ADump.DeclaredDataLength <> 4096) then
    begin
      ADump.Status := ypsMalformed;
      ADump.Detail := 'VMEM dump must declare 4096 data bytes';
      Result := True;
      Exit;
    end;
  end;

  ExpectedFrameLength := Int64(ADump.DeclaredDataLength) + 8;
  if (ADump.DeclaredDataLength < 0) or (AFrame.Length <> ExpectedFrameLength) then
  begin
    ADump.Status := ypsMalformed;
    ADump.Detail := Format('Declared payload is %d bytes but frame contains %d',
      [ADump.DeclaredDataLength, ADump.ActualDataLength]);
    Result := True;
    Exit;
  end;

  SetLength(Data, ADump.DeclaredDataLength);
  for I := 0 to High(Data) do
  begin
    if not ReadByteAt(AStream, AFrame.Offset + 6 + I, Data[I]) then
    begin
      ADump.Status := ypsMalformed;
      ADump.Detail := 'Unexpected end of stream while reading payload';
      Result := True;
      Exit;
    end;
    if Data[I] > $7F then
    begin
      ADump.Status := ypsInvalid7BitData;
      ADump.Detail := 'Payload contains a byte outside the MIDI 7-bit data range';
      Result := True;
      Exit;
    end;
  end;

  if not ReadByteAt(AStream, AFrame.Offset + AFrame.Length - 2, ADump.Checksum) then
  begin
    ADump.Status := ypsMalformed;
    Result := True;
    Exit;
  end;
  if ADump.Checksum > $7F then
  begin
    ADump.Status := ypsInvalid7BitData;
    ADump.Detail := 'Yamaha checksum byte is outside the MIDI 7-bit data range';
    Result := True;
    Exit;
  end;
  ADump.CalculatedChecksum := YamahaChecksum(Data);
  if ADump.Checksum = ADump.CalculatedChecksum then
  begin
    ADump.Status := ypsValid;
    if ADump.Detail = '' then
      case ADump.Kind of
        ydkVCED: ADump.Detail := 'Yamaha 4-OP VCED voice dump';
        ydkVMEM: ADump.Detail := 'Yamaha 4-OP VMEM 32-voice bank dump';
      end;
  end
  else
  begin
    ADump.Status := ypsChecksumMismatch;
    ADump.Detail := Format('Checksum mismatch: received $%.2x, expected $%.2x',
      [ADump.Checksum, ADump.CalculatedChecksum]);
  end;
  Result := True;
end;

procedure ScanYamaha4OP(AStream: TStream; out ADumps: TYamaha4OPDumps;
  AIncludeUnsupported: Boolean);
var
  Frames: TSysExFrames;
  Dump: TYamaha4OPDump;
  I, N: Integer;
begin
  SetLength(ADumps, 0);
  ScanSysEx(AStream, Frames, True);
  for I := 0 to High(Frames) do
    if ParseYamaha4OPFrame(AStream, Frames[I], Dump) then
    begin
      if AIncludeUnsupported or (Dump.Status <> ypsUnsupported) then
      begin
        N := Length(ADumps);
        SetLength(ADumps, N + 1);
        ADumps[N] := Dump;
      end;
    end;
end;

end.
