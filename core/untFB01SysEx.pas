unit untFB01SysEx;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils, untFB01Data;

type
  TFB01DumpKind = (fdkUnknown, fdkVoice, fdkBank0, fdkBank);
  TFB01DumpInfo = record
    Kind: TFB01DumpKind;
    Channel: Byte;
    SystemNumber: Byte;
    Instrument: Byte;
    BankNumber: Byte;
    Offset: Int64;
    Length: Int64;
    ChecksumValid: Boolean;
    Detail: string;
  end;
  TFB01DumpInfos = array of TFB01DumpInfo;

function FB01Checksum(const AData: array of Byte): Byte;
function FB01DecodeNibbleData(const AEncoded: array of Byte;
  out ADecoded: TBytes; out AError: string): Boolean;
function FB01EncodeNibbleData(const ADecoded: array of Byte): TBytes;
function FB01ParseSysEx(AStream: TStream; out AVoices: TFB01VoiceArray;
  out AInfos: TFB01DumpInfos; out AError: string): Boolean;
function FB01WriteVoiceSysEx(const AVoice: TFB01Voice; ASystem,
  AInstrument: Byte; AStream: TStream; out AError: string): Boolean;
function FB01WriteBank0SysEx(const AVoices: TFB01VoiceArray; AChannel: Byte;
  AStream: TStream; out AError: string): Boolean;

implementation

function FB01Checksum(const AData: array of Byte): Byte;
var I: SizeInt; Sum: QWord;
begin
  Sum := 0;
  for I := 0 to High(AData) do Inc(Sum, AData[I]);
  Result := Byte((128 - (Sum and $7F)) and $7F);
end;

function FB01DecodeNibbleData(const AEncoded: array of Byte;
  out ADecoded: TBytes; out AError: string): Boolean;
var I: SizeInt;
begin
  SetLength(ADecoded, 0);
  AError := '';
  Result := False;
  if (Length(AEncoded) = 0) or ((Length(AEncoded) and 1) <> 0) then
  begin AError := 'Nibble payload must contain a non-zero even number of bytes'; Exit end;
  SetLength(ADecoded, Length(AEncoded) div 2);
  for I := 0 to High(ADecoded) do
  begin
    if (AEncoded[I * 2] > $0F) or (AEncoded[I * 2 + 1] > $0F) then
    begin AError := Format('Invalid 4-bit data at encoded offset %d', [I * 2]); Exit end;
    ADecoded[I] := AEncoded[I * 2] or (AEncoded[I * 2 + 1] shl 4);
  end;
  Result := True;
end;

function FB01EncodeNibbleData(const ADecoded: array of Byte): TBytes;
var I: SizeInt;
begin
  SetLength(Result, Length(ADecoded) * 2);
  for I := 0 to High(ADecoded) do
  begin
    Result[I * 2] := ADecoded[I] and $0F;
    Result[I * 2 + 1] := (ADecoded[I] shr 4) and $0F;
  end;
end;

function ReadByteAt(S: TStream; P: Int64; out B: Byte): Boolean;
begin
  Result := (P >= 0) and (P < S.Size);
  if Result then begin S.Position := P; Result := S.Read(B, 1) = 1 end;
end;

function ParseChunk(S: TStream; var P: Int64; ExpectedCount: Integer;
  out Decoded: TBytes; out ErrorText: string): Boolean;
var CountMSB, CountLSB, B, Checksum: Byte; Encoded: TBytes;
  I: Integer; Sum: QWord;
begin
  Result := False;
  ErrorText := '';
  SetLength(Decoded, 0);
  if not ReadByteAt(S, P, CountMSB) or not ReadByteAt(S, P + 1, CountLSB) then
  begin ErrorText := 'Missing FB-01 bulk block byte count'; Exit end;
  Inc(P, 2);
  if ((Integer(CountMSB) shl 7) or CountLSB) <> ExpectedCount then
  begin ErrorText := Format('Unexpected FB-01 block length (expected %d encoded bytes)', [ExpectedCount]); Exit end;
  if P + ExpectedCount + 1 > S.Size then
  begin ErrorText := 'Truncated FB-01 bulk block'; Exit end;
  SetLength(Encoded, ExpectedCount);
  Sum := 0;
  for I := 0 to ExpectedCount - 1 do
  begin
    if not ReadByteAt(S, P + I, B) then begin ErrorText := 'Truncated FB-01 data'; Exit end;
    if B > $0F then begin ErrorText := Format('Invalid FB-01 nibble at offset %d', [P + I]); Exit end;
    Encoded[I] := B;
    Inc(Sum, B);
  end;
  Inc(P, ExpectedCount);
  if not ReadByteAt(S, P, Checksum) then begin ErrorText := 'Missing FB-01 block checksum'; Exit end;
  Inc(P);
  if Checksum <> Byte((128 - (Sum and $7F)) and $7F) then
  begin ErrorText := Format('FB-01 checksum mismatch: received $%.2x expected $%.2x',
    [Checksum, Byte((128 - (Sum and $7F)) and $7F)]); Exit end;
  if not FB01DecodeNibbleData(Encoded, Decoded, ErrorText) then Exit;
  Result := True;
end;

procedure AddInfo(var Infos: TFB01DumpInfos; const Info: TFB01DumpInfo);
var N: Integer;
begin N := Length(Infos); SetLength(Infos, N + 1); Infos[N] := Info end;

function FB01ParseSysEx(AStream: TStream; out AVoices: TFB01VoiceArray;
  out AInfos: TFB01DumpInfos; out AError: string): Boolean;
var P, StartPos, FrameEnd: Int64; B, SubStatus, Msg, Op1, Op2, BankNo: Byte;
  Info: TFB01DumpInfo; Chunk1, Chunk2: TBytes; Data: TBytes;
  I, V, Base, ParsedVoices, VoiceStartCount: Integer; Err: string;
  ValidCount: Integer; FrameTerminated: Boolean;
begin
  SetLength(AVoices, 0); SetLength(AInfos, 0); AError := '';
  Result := False; P := 0; ValidCount := 0;
  if AStream = nil then
  begin AError := 'Input stream is nil'; Exit end;
  while P < AStream.Size do
  begin
    if not ReadByteAt(AStream, P, B) then Break;
    if B <> $F0 then begin Inc(P); Continue end;
    StartPos := P; VoiceStartCount := Length(AVoices); Inc(P);
    if not ReadByteAt(AStream, P, B) or (B <> $43) then begin Inc(P); Continue end;
    Inc(P);
    if not ReadByteAt(AStream, P, SubStatus) then Break;
    Inc(P);
    FillChar(Info, SizeOf(Info), 0);
    Info.Offset := StartPos; Info.ChecksumValid := False;
    Info.Kind := fdkUnknown;
    if SubStatus = $75 then
    begin
      Info.SystemNumber := 0;
      if not ReadByteAt(AStream, P, B) then Break;
      Info.SystemNumber := B and $0F; Inc(P);
      if not ReadByteAt(AStream, P, Msg) then Break; Inc(P);
      if (((Msg >= $01) and (Msg <= $07)) or ((Msg >= $28) and (Msg <= $2F))) then
      begin
        Info.Kind := fdkVoice; Info.Instrument := Msg and $07;
        if not ReadByteAt(AStream, P, Op1) or not ReadByteAt(AStream, P + 1, Op2) then Break;
        Inc(P, 2);
        if (Op1 <> 0) or (Op2 <> 0) then Info.Kind := fdkUnknown
        else if ParseChunk(AStream, P, 128, Data, Err) and (Length(Data) = 64) then
        begin
          V := Length(AVoices); SetLength(AVoices, V + 1);
          Move(Data[0], AVoices[V].Data[0], 64);
          Info.ChecksumValid := True; Inc(ValidCount);
        end
        else Info.Detail := Err;
      end
      else if (Msg = $00) or (Msg = $20) then
      begin
        if not ReadByteAt(AStream, P, Op1) or not ReadByteAt(AStream, P + 1, BankNo) then Break;
        Inc(P, 2);
        if (Op1 <> 0) or (BankNo > 7) then Info.Kind := fdkUnknown
        else
        begin
          Info.Kind := fdkBank; Info.BankNumber := BankNo;
          // TXconvert-compatible FB-01 bank: 32-byte identifier block,
          // followed by 48 independently checksummed 64-byte voice records.
          if ParseChunk(AStream, P, 64, Chunk1, Err) and (Length(Chunk1) = 32) then
          begin
            Base := Length(AVoices);
            ParsedVoices := 0;
            for V := 0 to FB01_BANK_VOICES - 1 do
            begin
              if not ParseChunk(AStream, P, 128, Data, Err) or
                 (Length(Data) <> FB01_VOICE_SIZE) then Break;
              SetLength(AVoices, Base + V + 1);
              Move(Data[0], AVoices[Base + V].Data[0], FB01_VOICE_SIZE);
              Inc(ParsedVoices);
            end;
            if ParsedVoices = FB01_BANK_VOICES then
            begin
              Info.ChecksumValid := True; Inc(ValidCount);
            end
            else
            begin
              SetLength(AVoices, Base);
              Info.Detail := Err;
            end;
          end
          else Info.Detail := Err;
        end;
      end;
    end
    else if (SubStatus and $F0) = $00 then
    begin
      if not ReadByteAt(AStream, P, Msg) then Break;
      Inc(P);
      if Msg = $0C then
      begin
        Info.Kind := fdkBank0; Info.Channel := SubStatus and $0F;
        if ParseChunk(AStream, P, 4096, Chunk1, Err) and
           ParseChunk(AStream, P, 2112, Chunk2, Err) then
        begin
          SetLength(Data, Length(Chunk1) + Length(Chunk2));
          if Length(Chunk1) > 0 then Move(Chunk1[0], Data[0], Length(Chunk1));
          if Length(Chunk2) > 0 then Move(Chunk2[0], Data[Length(Chunk1)], Length(Chunk2));
          if Length(Data) = 3104 then
          begin
            Base := Length(AVoices); SetLength(AVoices, Base + FB01_BANK_VOICES);
            for V := 0 to FB01_BANK_VOICES - 1 do
              Move(Data[32 + V * FB01_VOICE_SIZE], AVoices[Base + V].Data[0], FB01_VOICE_SIZE);
            Info.ChecksumValid := True; Inc(ValidCount);
          end
          else Info.Detail := 'Decoded FB-01 bank payload is not 3,104 bytes';
        end
        else Info.Detail := Err;
      end;
    end;
    // Advance to the end of this frame. This also safely skips unknown FB-01 messages.
    FrameEnd := P;
    while (FrameEnd < AStream.Size) and ReadByteAt(AStream, FrameEnd, B) and (B <> $F7) do Inc(FrameEnd);
    FrameTerminated := (FrameEnd < AStream.Size) and
      ReadByteAt(AStream, FrameEnd, B) and (B = $F7);
    if FrameTerminated then
      P := FrameEnd + 1
    else
    begin
      P := AStream.Size;
      if Info.ChecksumValid then Dec(ValidCount);
      SetLength(AVoices, VoiceStartCount);
      Info.ChecksumValid := False;
      if Info.Detail = '' then Info.Detail := 'Unterminated FB-01 SysEx frame (missing F7)';
    end;
    if Info.Kind <> fdkUnknown then
    begin
      Info.Length := P - StartPos;
      if not Info.ChecksumValid and (Info.Detail = '') then Info.Detail := 'Recognized FB-01 message but payload was not validated';
      AddInfo(AInfos, Info);
    end;
  end;
  Result := ValidCount > 0;
  if not Result then AError := 'No valid supported FB-01 voice or bank SysEx dump found';
end;

function WriteNibbleChunk(AStream: TStream; const Data: array of Byte;
  out AError: string): Boolean;
var Encoded: TBytes; Count: Integer; Check: Byte;
begin
  Result := False; AError := '';
  Encoded := FB01EncodeNibbleData(Data);
  Count := Length(Encoded);
  if Count > $3FFF then begin AError := 'FB-01 block exceeds 14-bit count'; Exit end;
  AStream.WriteByte((Count shr 7) and $7F);
  AStream.WriteByte(Count and $7F);
  if Count > 0 then AStream.WriteBuffer(Encoded[0], Count);
  Check := FB01Checksum(Encoded);
  AStream.WriteByte(Check);
  Result := True;
end;

function FB01WriteVoiceSysEx(const AVoice: TFB01Voice; ASystem,
  AInstrument: Byte; AStream: TStream; out AError: string): Boolean;
var Data: array[0..FB01_VOICE_SIZE - 1] of Byte; I: Integer;
begin
  Result := False; AError := '';
  if (ASystem > 15) or (AInstrument > 7) then begin AError := 'System must be 0..15 and instrument 0..7'; Exit end;
  if AStream = nil then begin AError := 'Output stream is nil'; Exit end;
  AStream.Size := 0; AStream.Position := 0;
  AStream.WriteByte($F0); AStream.WriteByte($43); AStream.WriteByte($75);
  AStream.WriteByte(ASystem); AStream.WriteByte($28 or AInstrument);
  AStream.WriteByte(0); AStream.WriteByte(0);
  AStream.WriteByte(1); AStream.WriteByte(0); // 128 encoded nibble bytes
  for I := 0 to 63 do Data[I] := AVoice.Data[I];
  // Header count is already written; only the encoded payload and checksum follow.
  for I := 0 to 63 do begin AStream.WriteByte(Data[I] and $0F); AStream.WriteByte(Data[I] shr 4) end;
  AStream.WriteByte(FB01Checksum(FB01EncodeNibbleData(Data)));
  AStream.WriteByte($F7);
  Result := True;
end;

function FB01WriteBank0SysEx(const AVoices: TFB01VoiceArray; AChannel: Byte;
  AStream: TStream; out AError: string): Boolean;
var Header: array[0..31] of Byte; V, I: Integer;
const HeaderText: AnsiString = 'YAMAHA FB-01 VOICEDATA          ';
begin
  Result := False; AError := '';
  if Length(AVoices) <> FB01_BANK_VOICES then begin AError := 'A complete FB-01 bank must contain exactly 48 voices'; Exit end;
  if AChannel > 15 then begin AError := 'MIDI channel must be 0..15'; Exit end;
  if AStream = nil then begin AError := 'Output stream is nil'; Exit end;
  FillChar(Header, SizeOf(Header), 0);
  for I := 1 to Length(HeaderText) do Header[I - 1] := Ord(HeaderText[I]);
  AStream.Size := 0; AStream.Position := 0;
  AStream.WriteByte($F0); AStream.WriteByte($43); AStream.WriteByte($75);
  AStream.WriteByte(AChannel); AStream.WriteByte($00); AStream.WriteByte($00); AStream.WriteByte($00);
  if not WriteNibbleChunk(AStream, Header, AError) then Exit;
  for V := 0 to FB01_BANK_VOICES - 1 do
    if not WriteNibbleChunk(AStream, AVoices[V].Data, AError) then Exit;
  AStream.WriteByte($F7);
  Result := True;
end;

end.
