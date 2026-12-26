unit untMQFormBankCompare;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

procedure CompareFormBankPayloadDirectory(const ADirectory: string;
  ADest: TStrings; AMaxPayloadSize: Int64 = 16777216);

implementation

type
  TPayloadItem = record
    ID: string;
    FileName: string;
    Data: TBytes;
  end;
  TPayloadItems = array of TPayloadItem;

procedure CollectFiles(const ADir: string; AFiles: TStrings);
var
  SR: TSearchRec;
  R: Integer;
  P: string;
begin
  R := FindFirst(IncludeTrailingPathDelimiter(ADir) + '*', faAnyFile, SR);
  if R <> 0 then Exit;
  try
    repeat
      if (SR.Name = '.') or (SR.Name = '..') then Continue;
      P := IncludeTrailingPathDelimiter(ADir) + SR.Name;
      if (SR.Attr and faDirectory) <> 0 then
        CollectFiles(P, AFiles)
      else if (ExtractFileName(P) <> '') and
        (Pos('.payload.bin', LowerCase(ExtractFileName(P))) > 0) then
        AFiles.Add(P);
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
end;

function PayloadID(const AFileName: string): string;
var
  N: string;
  P: SizeInt;
begin
  N := ExtractFileName(AFileName);
  P := Pos('.payload.bin', LowerCase(N));
  if P <= 0 then Exit('');
  N := Copy(N, 1, P - 1);
  P := LastDelimiter('_', N);
  if P <= 0 then Exit('');
  Result := Copy(N, P + 1, MaxInt);
end;

function LoadPayload(const AFileName: string; AMaxSize: Int64;
  out AData: TBytes): Boolean;
var
  S: TFileStream;
begin
  Result := False;
  SetLength(AData, 0);
  try
    S := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  except
    Exit(False);
  end;
  try
    try
      if (S.Size < 0) or (S.Size > AMaxSize) or (S.Size > High(SizeInt)) then Exit;
      SetLength(AData, SizeInt(S.Size));
      if S.Size > 0 then
        if S.Read(AData[0], SizeInt(S.Size)) <> SizeInt(S.Size) then Exit;
      Result := True;
    except
      SetLength(AData, 0);
      Result := False;
    end;
  finally
    S.Free;
  end;
end;

function SameBytes(const A, B: TBytes): Boolean;
begin
  Result := False;
  if Length(A) <> Length(B) then Exit;
  if Length(A) = 0 then Exit(True);
  Result := CompareByte(A[0], B[0], Length(A)) = 0;
end;

function ByteHex(B: Byte): string;
begin
  Result := '$' + IntToHex(B, 2);
end;

procedure CompareFormBankPayloadDirectory(const ADirectory: string;
  ADest: TStrings; AMaxPayloadSize: Int64);
var
  Files: TStringList;
  Items: TPayloadItems;
  I, J, K, L, Count, InvariantCount, VariableCount: Integer;
  GroupKey, OtherKey, Values: string;
  Seen: array of Boolean;
  IsFirst: Boolean;
begin
  ADest.Clear;
  ADest.Add('Format=GenericFORMBANKPayloadComparison');
  ADest.Add('Directory=' + ExpandFileName(ADirectory));
  Files := TStringList.Create;
  try
    CollectFiles(ADirectory, Files);
    SetLength(Items, 0);
    for I := 0 to Files.Count - 1 do
    begin
      SetLength(Items, Length(Items) + 1);
      Items[High(Items)].FileName := Files[I];
      Items[High(Items)].ID := PayloadID(Files[I]);
      if not LoadPayload(Files[I], AMaxPayloadSize, Items[High(Items)].Data) then
      begin
        ADest.Add('SKIPPED file="' + Files[I] + '" reason="over_size_limit_or_read_error"');
        SetLength(Items, Length(Items) - 1);
      end;
    end;
    ADest.Add('PayloadFiles=' + IntToStr(Length(Items)));
    SetLength(Seen, Length(Items));
    for I := 0 to High(Items) do
    begin
      if Seen[I] or (Items[I].ID = '') then Continue;
      GroupKey := Items[I].ID + ':' + IntToStr(Length(Items[I].Data));
      Count := 0;
      for J := I to High(Items) do
      begin
        OtherKey := Items[J].ID + ':' + IntToStr(Length(Items[J].Data));
        if OtherKey = GroupKey then Inc(Count);
      end;
      if Count < 2 then
      begin
        { Keep singleton size groups visible: a lone payload of a different
          length is still important corpus evidence. }
        Seen[I] := True;
        ADest.Add(Format('GROUP id="%s" size=%d files=1 invariant_positions=%d variable_positions=0',
          [Items[I].ID, Length(Items[I].Data), Length(Items[I].Data)]));
        ADest.Add(Format('MEMBER id="%s" size=%d file="%s"',
          [Items[I].ID, Length(Items[I].Data), Items[I].FileName]));
        Continue;
      end;
      InvariantCount := 0;
      VariableCount := 0;
      for K := 0 to High(Items[I].Data) do
      begin
        IsFirst := True;
        for J := I + 1 to High(Items) do
        begin
          OtherKey := Items[J].ID + ':' + IntToStr(Length(Items[J].Data));
          if (OtherKey = GroupKey) and
             (Items[J].Data[K] <> Items[I].Data[K]) then
            IsFirst := False;
        end;
        if IsFirst then Inc(InvariantCount) else Inc(VariableCount);
      end;
      ADest.Add(Format('GROUP id="%s" size=%d files=%d invariant_positions=%d variable_positions=%d',
        [Items[I].ID, Length(Items[I].Data), Count, InvariantCount, VariableCount]));
      for J := I to High(Items) do
      begin
        OtherKey := Items[J].ID + ':' + IntToStr(Length(Items[J].Data));
        if OtherKey = GroupKey then
          ADest.Add(Format('MEMBER id="%s" size=%d file="%s"',
            [Items[J].ID, Length(Items[J].Data), Items[J].FileName]));
      end;
      for K := 0 to High(Items[I].Data) do
      begin
        Values := '';
        IsFirst := True;
        for J := I to High(Items) do
        begin
          OtherKey := Items[J].ID + ':' + IntToStr(Length(Items[J].Data));
          if OtherKey <> GroupKey then Continue;
          if Pos(' ' + ByteHex(Items[J].Data[K]) + ' ', ' ' + Values + ' ') = 0 then
          begin
            if Values <> '' then Values := Values + ' ';
            Values := Values + ByteHex(Items[J].Data[K]);
          end;
          if Items[J].Data[K] <> Items[I].Data[K] then IsFirst := False;
        end;
        if not IsFirst then
          ADest.Add(Format('VARIABLE id="%s" size=%d offset=%d values="%s"',
            [Items[I].ID, Length(Items[I].Data), K, Values]));
      end;
      { Compare every pair in the group. Comparing only against Items[I]
        misses duplicate pairs when neither member equals the first item. }
      for J := I to High(Items) do
      begin
        OtherKey := Items[J].ID + ':' + IntToStr(Length(Items[J].Data));
        if OtherKey <> GroupKey then Continue;
        Seen[J] := True;
        for L := J + 1 to High(Items) do
        begin
          OtherKey := Items[L].ID + ':' + IntToStr(Length(Items[L].Data));
          if (OtherKey = GroupKey) and SameBytes(Items[J].Data, Items[L].Data) then
            ADest.Add(Format('DUPLICATE id="%s" size=%d file1="%s" file2="%s"',
              [Items[J].ID, Length(Items[J].Data), Items[J].FileName, Items[L].FileName]));
        end;
      end;
    end;
    ADest.Add('ComparisonComplete=True');
  finally
    Files.Free;
  end;
end;

end.
