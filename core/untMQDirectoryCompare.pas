unit untMQDirectoryCompare;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

procedure CompareDirectories(const ALeftDirectory, ARightDirectory: string;
  ADest: TStrings);

implementation

uses untSHA256;

type
  TFileItem = record
    RelativeName: string;
    FullName: string;
    FileSize: Int64;
    SHA256: string;
  end;
  TFileItems = array of TFileItem;

procedure CollectFiles(const ABase, ACurrent, ASide: string;
  var AItems: TFileItems; ASkipped: TStrings);
var
  SR: TSearchRec;
  R: Integer;
  FullName: string;
  Item: TFileItem;
  S: TFileStream;
begin
  R := FindFirst(IncludeTrailingPathDelimiter(ACurrent) + '*', faAnyFile, SR);
  if R <> 0 then Exit;
  try
    repeat
      if (SR.Name = '.') or (SR.Name = '..') then Continue;
      FullName := IncludeTrailingPathDelimiter(ACurrent) + SR.Name;
      if (SR.Attr and faDirectory) <> 0 then
        CollectFiles(ABase, FullName, ASide, AItems, ASkipped)
      else
      begin
        try
          S := TFileStream.Create(FullName, fmOpenRead or fmShareDenyNone);
          try
            Item.RelativeName := Copy(FullName,
              Length(IncludeTrailingPathDelimiter(ABase)) + 1, MaxInt);
            Item.RelativeName := StringReplace(Item.RelativeName, #92, '/',
              [rfReplaceAll]);
            Item.FullName := FullName;
            Item.FileSize := S.Size;
            Item.SHA256 := SHA256StreamHex(S);
            SetLength(AItems, Length(AItems) + 1);
            AItems[High(AItems)] := Item;
          finally
            S.Free;
          end;
        except
          ASkipped.Add(ASide + ':' + Copy(FullName,
            Length(IncludeTrailingPathDelimiter(ABase)) + 1, MaxInt));
        end;
      end;
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
end;

procedure QuickSort(var AItems: TFileItems; L, R: Integer);
var
  I, J: Integer;
  Pivot: string;
  T: TFileItem;
begin
  I := L;
  J := R;
  Pivot := AItems[(L + R) div 2].RelativeName;
  repeat
    while CompareStr(AItems[I].RelativeName, Pivot) < 0 do Inc(I);
    while CompareStr(AItems[J].RelativeName, Pivot) > 0 do Dec(J);
    if I <= J then
    begin
      T := AItems[I];
      AItems[I] := AItems[J];
      AItems[J] := T;
      Inc(I);
      Dec(J);
    end;
  until I > J;
  if L < J then QuickSort(AItems, L, J);
  if I < R then QuickSort(AItems, I, R);
end;

function FilesEqual(const AName1, AName2: string): Boolean;
var
  A, B: TFileStream;
  BA, BB: array[0..65535] of Byte;
  NA, NB: LongInt;
begin
  Result := False;
  A := TFileStream.Create(AName1, fmOpenRead or fmShareDenyNone);
  try
    B := TFileStream.Create(AName2, fmOpenRead or fmShareDenyNone);
    try
      if A.Size <> B.Size then Exit;
      repeat
        NA := A.Read(BA, SizeOf(BA));
        NB := B.Read(BB, SizeOf(BB));
        if NA <> NB then Exit;
        if (NA > 0) and (CompareByte(BA[0], BB[0], NA) <> 0) then Exit;
      until NA = 0;
      Result := True;
    finally
      B.Free;
    end;
  finally
    A.Free;
  end;
end;

function FindByName(const AItems: TFileItems; const AName: string): Integer;
var
  L, H, M, C: Integer;
begin
  L := 0;
  H := High(AItems);
  while L <= H do
  begin
    M := (L + H) div 2;
    C := CompareStr(AItems[M].RelativeName, AName);
    if C = 0 then Exit(M);
    if C < 0 then L := M + 1 else H := M - 1;
  end;
  Result := -1;
end;

procedure CompareDirectories(const ALeftDirectory, ARightDirectory: string;
  ADest: TStrings);
var
  LeftItems, RightItems: TFileItems;
  I, J, K, SamePath, ChangedSize, ChangedBytes, LeftOnly, RightOnly,
    RenamePairs: Integer;
  UsedRight: array of Boolean;
  Skipped: TStringList;
  LBase, RBase: string;
begin
  ADest.Clear;
  LBase := ExcludeTrailingPathDelimiter(ExpandFileName(ALeftDirectory));
  RBase := ExcludeTrailingPathDelimiter(ExpandFileName(ARightDirectory));
  if not DirectoryExists(LBase) then
    raise Exception.Create('Left directory not found: ' + LBase);
  if not DirectoryExists(RBase) then
    raise Exception.Create('Right directory not found: ' + RBase);
  ADest.Add('Format=GenericDirectoryComparison');
  ADest.Add('Left=' + LBase);
  ADest.Add('Right=' + RBase);
  SetLength(LeftItems, 0);
  SetLength(RightItems, 0);
  Skipped := TStringList.Create;
  try
    CollectFiles(LBase, LBase, 'LEFT', LeftItems, Skipped);
    CollectFiles(RBase, RBase, 'RIGHT', RightItems, Skipped);
    if Length(LeftItems) > 1 then QuickSort(LeftItems, 0, High(LeftItems));
    if Length(RightItems) > 1 then QuickSort(RightItems, 0, High(RightItems));
    for I := 0 to High(LeftItems) do
      ADest.Add('FILE side="LEFT" path="' + LeftItems[I].RelativeName +
        '" size=' + IntToStr(LeftItems[I].FileSize) +
        ' sha256=' + LeftItems[I].SHA256);
    for I := 0 to High(RightItems) do
      ADest.Add('FILE side="RIGHT" path="' + RightItems[I].RelativeName +
        '" size=' + IntToStr(RightItems[I].FileSize) +
        ' sha256=' + RightItems[I].SHA256);
    SetLength(UsedRight, Length(RightItems));
    SamePath := 0;
    ChangedSize := 0;
    ChangedBytes := 0;
    LeftOnly := 0;
    RightOnly := 0;
    RenamePairs := 0;

    for I := 0 to High(LeftItems) do
    begin
      J := FindByName(RightItems, LeftItems[I].RelativeName);
      if J >= 0 then
      begin
        UsedRight[J] := True;
        if (LeftItems[I].FileSize = RightItems[J].FileSize) and
           (LeftItems[I].SHA256 = RightItems[J].SHA256) and
           FilesEqual(LeftItems[I].FullName, RightItems[J].FullName) then
        begin
          Inc(SamePath);
          ADest.Add('SAME_PATH_IDENTICAL name="' + LeftItems[I].RelativeName +
            '" size=' + IntToStr(LeftItems[I].FileSize));
        end
        else if LeftItems[I].FileSize <> RightItems[J].FileSize then
        begin
          Inc(ChangedSize);
          ADest.Add('SAME_PATH_SIZE_CHANGED name="' + LeftItems[I].RelativeName +
            '" left_size=' + IntToStr(LeftItems[I].FileSize) +
            ' right_size=' + IntToStr(RightItems[J].FileSize));
        end
        else
        begin
          Inc(ChangedBytes);
          ADest.Add('SAME_PATH_BYTES_CHANGED name="' + LeftItems[I].RelativeName +
            '" size=' + IntToStr(LeftItems[I].FileSize));
        end;
      end;
    end;

    for I := 0 to High(LeftItems) do
      if FindByName(RightItems, LeftItems[I].RelativeName) < 0 then
      begin
        J := -1;
        for K := 0 to High(RightItems) do
          if (not UsedRight[K]) and
             (LeftItems[I].FileSize = RightItems[K].FileSize) and
             (LeftItems[I].SHA256 = RightItems[K].SHA256) then
            if FilesEqual(LeftItems[I].FullName, RightItems[K].FullName) then
            begin
              J := K;
              Break;
            end;
        if J >= 0 then
        begin
          UsedRight[J] := True;
          Inc(RenamePairs);
          ADest.Add('IDENTICAL_CONTENT_DIFFERENT_PATH left="' +
            LeftItems[I].RelativeName + '" right="' +
            RightItems[J].RelativeName + '" size=' +
            IntToStr(LeftItems[I].FileSize));
        end
        else
        begin
          Inc(LeftOnly);
          ADest.Add('LEFT_ONLY name="' + LeftItems[I].RelativeName +
            '" size=' + IntToStr(LeftItems[I].FileSize));
        end;
      end;

    for J := 0 to High(RightItems) do
      if not UsedRight[J] then
      begin
        if FindByName(LeftItems, RightItems[J].RelativeName) < 0 then
        begin
          Inc(RightOnly);
          ADest.Add('RIGHT_ONLY name="' + RightItems[J].RelativeName +
            '" size=' + IntToStr(RightItems[J].FileSize));
        end;
      end;

    ADest.Add('LeftFiles=' + IntToStr(Length(LeftItems)));
    ADest.Add('RightFiles=' + IntToStr(Length(RightItems)));
    ADest.Add('SamePathIdentical=' + IntToStr(SamePath));
    ADest.Add('SamePathSizeChanged=' + IntToStr(ChangedSize));
    ADest.Add('SamePathBytesChanged=' + IntToStr(ChangedBytes));
    ADest.Add('IdenticalContentDifferentPath=' + IntToStr(RenamePairs));
    ADest.Add('LeftOnly=' + IntToStr(LeftOnly));
    ADest.Add('RightOnly=' + IntToStr(RightOnly));
    for I := 0 to Skipped.Count - 1 do
      ADest.Add('SKIPPED path="' + Skipped[I] + '" reason="read_error"');
    ADest.Add('SkippedFiles=' + IntToStr(Skipped.Count));
    ADest.Add('ComparisonComplete=True');
  finally
    Skipped.Free;
  end;
end;

end.
