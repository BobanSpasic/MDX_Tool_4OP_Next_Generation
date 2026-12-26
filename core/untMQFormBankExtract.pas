unit untMQFormBankExtract;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

procedure ExtractFormBankRecords(AStream: TStream; const AOutputDir: string;
  ADest: TStrings);

implementation

uses untBinaryUtils, untContainerScanner;

procedure CopyRange(AStream: TStream; AOffset, ASize: Int64;
  const AFileName: string);
var
  OutStream: TFileStream;
begin
  if (AOffset < 0) or (ASize < 0) or (AOffset > AStream.Size) or
     (ASize > AStream.Size - AOffset) then
    raise Exception.Create('Requested extraction range is outside input');
  ForceDirectories(ExtractFileDir(AFileName));
  OutStream := TFileStream.Create(AFileName, fmCreate);
  try
    AStream.Position := AOffset;
    if ASize > 0 then OutStream.CopyFrom(AStream, ASize);
  finally
    OutStream.Free;
  end;
end;

function SafeChunkID(const AID: AnsiString): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(AID) do
    if (AID[I] >= 'A') and (AID[I] <= 'Z') or
       (AID[I] >= 'a') and (AID[I] <= 'z') or
       (AID[I] >= '0') and (AID[I] <= '9') then
      Result := Result + AID[I]
    else
      Result := Result + '_';
  if Result = '' then Result := 'unknown';
end;

procedure ExtractFormBankRecords(AStream: TStream; const AOutputDir: string;
  ADest: TStrings);
var
  Chunks: TContainerChunks;
  I, J, BankIndex, ChildIndex: Integer;
  FormType: AnsiString;
  BankDir, FileName, PayloadFileName: string;
  RecordSize: Int64;
begin
  ADest.Clear;
  ForceDirectories(AOutputDir);
  ScanChunkContainers(AStream, Chunks);
  ADest.Add('Format=GenericFORMBANKExtraction');
  ADest.Add('FileSize=' + IntToStr(AStream.Size));
  ADest.Add('ScannedChunks=' + IntToStr(Length(Chunks)));
  BankIndex := 0;

  for I := 0 to High(Chunks) do
  begin
    if (Chunks[I].ID <> 'FORM') or (Chunks[I].DataSize < 4) then Continue;
    if not IsRangeValid(Chunks[I].DataOffset, 4, AStream.Size) then Continue;
    if not ReadFourCC(AStream, Chunks[I].DataOffset, FormType) or
       (FormType <> 'BANK') then Continue;

    RecordSize := 8 + Chunks[I].DataSize;
    if not IsRangeValid(Chunks[I].Offset, RecordSize, AStream.Size) then
    begin
      ADest.Add(Format('WARNING bank_candidate=%d offset=%d invalid_record_range',
        [BankIndex, Chunks[I].Offset]));
      Continue;
    end;

    BankDir := IncludeTrailingPathDelimiter(AOutputDir) +
      Format('bank_%4.4d', [BankIndex]);
    ForceDirectories(BankDir);
    CopyRange(AStream, Chunks[I].Offset, RecordSize,
      BankDir + PathDelim + 'bank_record.form');
    ADest.Add(Format('BANK index=%d offset=%d record_size=%d parent=%d path="bank_%4.4d/bank_record.form"',
      [BankIndex, Chunks[I].Offset, RecordSize, Chunks[I].ParentIndex,
       BankIndex]));

    ChildIndex := 0;
    for J := 0 to High(Chunks) do
      if Chunks[J].ParentIndex = I then
      begin
        FileName := Format('chunk_%4.4d_%s.bin',
          [ChildIndex, SafeChunkID(Chunks[J].ID)]);
        CopyRange(AStream, Chunks[J].Offset,
          8 + Chunks[J].DataSize,
          BankDir + PathDelim + 'chunks' + PathDelim + FileName);
        PayloadFileName := ChangeFileExt(FileName, '.payload.bin');
        CopyRange(AStream, Chunks[J].DataOffset, Chunks[J].DataSize,
          BankDir + PathDelim + 'payloads' + PathDelim + PayloadFileName);
        ADest.Add(Format('BANK_CHUNK bank=%d index=%d id="%s" offset=%d data_offset=%d data_size=%d record_size=%d file="bank_%4.4d/chunks/%s" payload_file="bank_%4.4d/payloads/%s"',
          [BankIndex, ChildIndex, String(Chunks[J].ID), Chunks[J].Offset,
           Chunks[J].DataOffset, Chunks[J].DataSize,
           8 + Chunks[J].DataSize, BankIndex, FileName,
           BankIndex, PayloadFileName]));
        Inc(ChildIndex);
      end;
    ADest.Add(Format('BANK_CHILD_CHUNKS bank=%d count=%d',
      [BankIndex, ChildIndex]));
    Inc(BankIndex);
  end;

  ADest.Add('FormBankRecords=' + IntToStr(BankIndex));
  if BankIndex = 0 then
    ADest.Add('Warning=No FORM BANK records found by the structural scanner');
end;

end.
