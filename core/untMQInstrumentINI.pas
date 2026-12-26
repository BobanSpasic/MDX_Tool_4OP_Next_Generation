unit untMQInstrumentINI;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

procedure InspectMQInstrumentINI(const AFileName: string; ADest: TStrings);

implementation

uses IniFiles;

function FlagText(AIni: TMemIniFile; const AName: string): string;
begin
  if AIni.ValueExists('Instrument', AName) then
    Result := AIni.ReadString('Instrument', AName, '<empty>')
  else
    Result := '<absent>';
end;

function FindResourceCaseInsensitive(const ADirectory, AFileName: string): string;
var
  Search: TSearchRec;
begin
  Result := '';
  if (ADirectory = '') or (AFileName = '') or not DirectoryExists(ADirectory) then
    Exit;
  if FindFirst(IncludeTrailingPathDelimiter(ADirectory) + '*', faAnyFile, Search) = 0 then
  begin
    repeat
      if ((Search.Attr and faDirectory) = 0) and SameText(Search.Name, AFileName) then
      begin
        Result := Search.Name;
        Break;
      end;
    until FindNext(Search) <> 0;
    FindClose(Search);
  end;
end;

procedure InspectMQInstrumentINI(const AFileName: string; ADest: TStrings);
var
  Ini: TMemIniFile;
  Lines, SeenIDs, Duplicates: TStringList;
  ModelName, DriverName, LineText, KeyText, ValueText: string;
  ResourceDir, ResourceMatch: string;
  DriverCount, I, PresentIDs, MissingIDs, EqPos, LineNo, DuplicateCount: Integer;
  InInstrument: Boolean;
begin
  ADest.Clear;
  if not FileExists(AFileName) then
    raise Exception.CreateFmt('Instrument INI not found: %s', [AFileName]);

  Ini := TMemIniFile.Create(AFileName);
  try
    ModelName := Ini.ReadString('Instrument', 'Name', '');
    DriverCount := Ini.ReadInteger('Instrument', 'NumDrivers', -1);
    if DriverCount < 0 then
      raise Exception.Create('Instrument INI has no valid NumDrivers value');
    if DriverCount > 4096 then
      raise Exception.CreateFmt('Unreasonable NumDrivers value: %d', [DriverCount]);

    ADest.Add('Format=MQInstrumentINI');
    ADest.Add('File=' + ExtractFileName(AFileName));
    ADest.Add('Instrument=' + ModelName);
    ADest.Add('Directory=' + Ini.ReadString('Instrument', 'Dir', ''));
    ADest.Add('NumDrivers=' + IntToStr(DriverCount));
    ADest.Add('Memory=' + Ini.ReadString('Instrument', 'Memory', ''));
    ADest.Add('FreeMem=' + Ini.ReadString('Instrument', 'FreeMem', ''));

    ResourceDir := ExpandFileName(IncludeTrailingPathDelimiter(ExtractFileDir(AFileName)) +
      Ini.ReadString('Instrument', 'Dir', ''));
    if DirectoryExists(ResourceDir) then
      ADest.Add('ResourceDirectory=' + ResourceDir)
    else
      ADest.Add('ResourceDirectoryMissing=' + ResourceDir);

    PresentIDs := 0;
    MissingIDs := 0;
    for I := 0 to DriverCount - 1 do
    begin
      DriverName := Ini.ReadString('Instrument', 'ID' + IntToStr(I), '');
      if DriverName = '' then
      begin
        Inc(MissingIDs);
        ADest.Add(Format('DRIVER %d MISSING_ID=true', [I]));
      end
      else
      begin
        Inc(PresentIDs);
        ResourceMatch := FindResourceCaseInsensitive(ResourceDir, DriverName);
        if ResourceMatch = '' then ResourceMatch := '<not-found>';
        ADest.Add(Format('DRIVER %d name="%s" resource_match="%s" instrument_flag=%s auto_flag=%s',
          [I, DriverName, ResourceMatch, FlagText(Ini, 'Ins' + IntToStr(I)),
           FlagText(Ini, 'Auto' + IntToStr(I))]));
      end;
    end;
    ADest.Add('PresentDriverIDs=' + IntToStr(PresentIDs));
    ADest.Add('MissingDriverIDs=' + IntToStr(MissingIDs));
    if MissingIDs > 0 then
      ADest.Add('Warning=One or more IDn entries are missing inside NumDrivers range');

    // TMemIniFile collapses duplicate keys. Scan the original text as well,
    // so malformed or unusual driver tables remain visible to the user.
    Lines := TStringList.Create;
    SeenIDs := TStringList.Create;
    Duplicates := TStringList.Create;
    try
      Lines.LoadFromFile(AFileName);
      InInstrument := False;
      for LineNo := 0 to Lines.Count - 1 do
      begin
        LineText := Trim(Lines[LineNo]);
        if (LineText <> '') and (LineText[1] = '[') then
          InInstrument := SameText(LineText, '[Instrument]')
        else if InInstrument and (LineText <> '') and
          (LineText[1] <> ';') and (LineText[1] <> '#') then
        begin
          EqPos := Pos('=', LineText);
          if EqPos > 1 then
          begin
            KeyText := Trim(Copy(LineText, 1, EqPos - 1));
            ValueText := Trim(Copy(LineText, EqPos + 1, MaxInt));
            if (Length(KeyText) > 2) and (Copy(KeyText, 1, 2) = 'ID') then
            begin
              if SeenIDs.IndexOf(KeyText) >= 0 then
              begin
                ResourceMatch := FindResourceCaseInsensitive(ResourceDir, ValueText);
                if ResourceMatch = '' then ResourceMatch := '<not-found>';
                Duplicates.Add(Format('%s line=%d value="%s" resource_match="%s"',
                  [KeyText, LineNo + 1, ValueText, ResourceMatch]));
              end
              else
                SeenIDs.Add(KeyText);
            end;
          end;
        end;
      end;
      DuplicateCount := Duplicates.Count;
      ADest.Add('DuplicateDriverIDEntries=' + IntToStr(DuplicateCount));
      for I := 0 to Duplicates.Count - 1 do
        ADest.Add('DUPLICATE ' + Duplicates[I]);
    finally
      Duplicates.Free;
      SeenIDs.Free;
      Lines.Free;
    end;
    if DuplicateCount > 0 then
      ADest.Add('Warning=Duplicate IDn keys exist in the source INI; effective values may hide earlier entries');

    ADest.Add('Bitmap=' + Ini.ReadString('Instrument', 'Bitmap', ''));
    ADest.Add('NumGroups=' + Ini.ReadString('Instrument', 'NumGroups', ''));
    ADest.Add('Version=' + Ini.ReadString('Instrument', 'Version', ''));
  finally
    Ini.Free;
  end;
end;

end.
