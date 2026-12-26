unit untMQFormBankProfile;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

procedure ProfileFormBankRecords(AStream: TStream; ADest: TStrings;
  AMaxPayloadForHash: Int64 = 16777216);

implementation

uses untBinaryUtils, untContainerScanner, untSHA256;

function ReadPayload(AStream: TStream; AOffset, ASize: Int64;
  out ABytes: TBytes): Boolean;
begin
  Result := False;
  SetLength(ABytes, 0);
  if (AOffset < 0) or (ASize < 0) or (AOffset > AStream.Size) or
     (ASize > AStream.Size - AOffset) or (ASize > High(SizeInt)) then Exit;
  SetLength(ABytes, SizeInt(ASize));
  AStream.Position := AOffset;
  if ASize > 0 then
    if AStream.Read(ABytes[0], SizeInt(ASize)) <> SizeInt(ASize) then Exit;
  Result := True;
end;

function BytesHex(const ABytes: TBytes; AStart, ACount: Integer): string;
var I, Last: Integer;
begin
  Result := '';
  if (AStart < 0) or (AStart >= Length(ABytes)) or (ACount <= 0) then Exit;
  Last := AStart + ACount - 1;
  if Last >= Length(ABytes) then Last := High(ABytes);
  for I := AStart to Last do
  begin
    if Result <> '' then Result := Result + ' ';
    Result := Result + IntToHex(ABytes[I], 2);
  end;
end;

procedure AddPrintableRuns(ADest: TStrings; const ABytes: TBytes;
  ABank, AChild: Integer);
var I, StartAt, RunLength: Integer; S: string;
begin
  I := 0;
  while I < Length(ABytes) do
  begin
    while (I < Length(ABytes)) and
      not ((ABytes[I] >= 32) and (ABytes[I] <= 126)) do Inc(I);
    StartAt := I;
    while (I < Length(ABytes)) and
      (ABytes[I] >= 32) and (ABytes[I] <= 126) do Inc(I);
    RunLength := I - StartAt;
    if RunLength >= 4 then
    begin
      SetLength(S, RunLength);
      Move(ABytes[StartAt], S[1], RunLength);
      ADest.Add(Format('PRINTABLE bank=%d child=%d offset=%d length=%d text="%s"',
        [ABank, AChild, StartAt, RunLength, StringReplace(S, '"', '''', [rfReplaceAll])]));
    end;
  end;
end;

procedure ProfileFormBankRecords(AStream: TStream; ADest: TStrings;
  AMaxPayloadForHash: Int64);
var
  Chunks: TContainerChunks;
  I, J, BankIndex, ChildIndex, N: Integer;
  FormType: AnsiString;
  Bytes: TBytes;
  HashValue, PrefixHex, SuffixHex: string;
begin
  ADest.Clear;
  ScanChunkContainers(AStream, Chunks);
  ADest.Add('Format=GenericFORMBANKMetadataProfile');
  ADest.Add('FileSize=' + IntToStr(AStream.Size));
  ADest.Add('ScannedChunks=' + IntToStr(Length(Chunks)));
  BankIndex := 0;
  for I := 0 to High(Chunks) do
  begin
    if (Chunks[I].ID <> 'FORM') or (Chunks[I].DataSize < 4) then Continue;
    if not ReadFourCC(AStream, Chunks[I].DataOffset, FormType) or
       (FormType <> 'BANK') then Continue;
    ADest.Add(Format('BANK index=%d offset=%d record_size=%d',
      [BankIndex, Chunks[I].Offset, 8 + Chunks[I].DataSize]));
    ChildIndex := 0;
    for J := 0 to High(Chunks) do
      if Chunks[J].ParentIndex = I then
      begin
        if not ReadPayload(AStream, Chunks[J].DataOffset,
          Chunks[J].DataSize, Bytes) then
          raise Exception.CreateFmt('Cannot read chunk payload at %d',
            [Chunks[J].DataOffset]);
        N := Length(Bytes);
        PrefixHex := BytesHex(Bytes, 0, 16);
        SuffixHex := '';
        if N > 16 then SuffixHex := BytesHex(Bytes, N - 16, 16)
        else SuffixHex := PrefixHex;
        if Chunks[J].DataSize <= AMaxPayloadForHash then
          HashValue := SHA256BytesHex(Bytes)
        else
          HashValue := 'skipped_over_limit';
        ADest.Add(Format('META bank=%d child=%d id="%s" offset=%d size=%d sha256=%s prefix="%s" suffix="%s"',
          [BankIndex, ChildIndex, String(Chunks[J].ID), Chunks[J].DataOffset,
           Chunks[J].DataSize, HashValue, PrefixHex, SuffixHex]));
        AddPrintableRuns(ADest, Bytes, BankIndex, ChildIndex);
        Inc(ChildIndex);
      end;
    ADest.Add(Format('BANK_CHILD_CHUNKS bank=%d count=%d',
      [BankIndex, ChildIndex]));
    Inc(BankIndex);
  end;
  ADest.Add('FormBankRecords=' + IntToStr(BankIndex));
end;

end.
