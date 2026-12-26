unit untMQSQLBLibrary;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

procedure ExtractSQLBLibrary(AStream: TStream; const AOutputDir: string;
  ADest: TStrings);

implementation

uses untBinaryUtils, untContainerScanner;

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
    Output.CopyFrom(AInput, ALength);
  finally
    Output.Free;
  end;
end;

function IsSQLBRoot(AStream: TStream): Boolean;
var
  ID: AnsiString;
  Size: LongWord;
begin
  Result := False;
  if AStream.Size < 12 then Exit;
  if not ReadFourCC(AStream, 0, ID) or (ID <> 'LIST') then Exit;
  if not ReadFourCC(AStream, 8, ID) or (ID <> 'SQLB') then Exit;
  AStream.Position := 4;
  if AStream.Read(Size, 4) <> 4 then Exit;
  // The generic scanner validates the big-endian LIST boundary. This local
  // check only identifies the list type; the declared size is checked below.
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
begin
  ADest.Clear;
  if not IsSQLBRoot(AStream) then
    raise Exception.Create('Not a LIST SQLB MidiQuest library');
  if not ReadFourCC(AStream, 0, ID) or (ID <> 'LIST') then
    raise Exception.Create('Invalid SQLB LIST header');
  AStream.Position := 4;
  if AStream.Read(RootSize, 4) <> 4 then
    raise Exception.Create('Missing SQLB LIST size');
  RootSize := ((RootSize and $000000FF) shl 24) or
    ((RootSize and $0000FF00) shl 8) or
    ((RootSize and $00FF0000) shr 8) or
    ((RootSize and $FF000000) shr 24);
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
  if BankCount = 0 then
    ADest.Add('Warning=No direct FORM BANK records found under LIST SQLB');
end;

end.
