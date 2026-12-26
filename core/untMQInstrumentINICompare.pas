unit untMQInstrumentINICompare;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

procedure CompareMQInstrumentINIFiles(const AFileNames: array of string;
  ADest: TStrings);

implementation

uses IniFiles;

type
  TINIModel = record
    FileName: string;
    ModelName: string;
    ResourceDir: string;
    NumDrivers: Integer;
    Settings: TStringList;
    RawLines: TStringList;
    DuplicateKeys: TStringList;
  end;
  TINIModels = array of TINIModel;

function QuoteValue(const S: string): string;
var
  T: string;
begin
  T := StringReplace(S, #92, #92 + #92, [rfReplaceAll]);
  T := StringReplace(T, '"', #92 + '"', [rfReplaceAll]);
  T := StringReplace(T, #13, #92 + 'r', [rfReplaceAll]);
  T := StringReplace(T, #10, #92 + 'n', [rfReplaceAll]);
  Result := '"' + T + '"';
end;

function ReadInstrumentSection(const AFileName: string;
  ASettings, ARawLines, ADuplicates: TStrings): string;
var
  Lines, Seen: TStringList;
  I, P: Integer;
  InSection: Boolean;
  LineText, KeyText, ValueText: string;
begin
  Result := '';
  Lines := TStringList.Create;
  Seen := TStringList.Create;
  try
    Seen.CaseSensitive := False;
    Lines.LoadFromFile(AFileName);
    InSection := False;
    for I := 0 to Lines.Count - 1 do
    begin
      LineText := Trim(Lines[I]);
      if (LineText <> '') and (LineText[1] = '[') then
      begin
        InSection := SameText(LineText, '[Instrument]');
        Continue;
      end;
      if not InSection or (LineText = '') or
         (LineText[1] = ';') or (LineText[1] = '#') then
        Continue;
      P := Pos('=', LineText);
      if P <= 1 then Continue;
      KeyText := Trim(Copy(LineText, 1, P - 1));
      ValueText := Trim(Copy(LineText, P + 1, MaxInt));
      if KeyText = '' then Continue;
      ARawLines.Add(KeyText + '=' + ValueText);
      if Seen.IndexOf(KeyText) >= 0 then
        ADuplicates.Add(KeyText + ' previous=' +
          QuoteValue(ASettings.Values[KeyText]) + ' current=' +
          QuoteValue(ValueText) + ' line=' + IntToStr(I + 1))
      else
        Seen.Add(KeyText);
      ASettings.Values[KeyText] := ValueText;
      if SameText(KeyText, 'Name') then Result := ValueText;
    end;
  finally
    Seen.Free;
    Lines.Free;
  end;
end;

function ResourceExists(const ADirectory, AName: string): string;
var
  SR: TSearchRec;
  R: Integer;
begin
  Result := '<not-checked>';
  if (AName = '') or not DirectoryExists(ADirectory) then Exit;
  Result := '<not-found>';
  R := FindFirst(IncludeTrailingPathDelimiter(ADirectory) + '*',
    faAnyFile, SR);
  if R <> 0 then Exit;
  try
    repeat
      if ((SR.Attr and faDirectory) = 0) and SameText(SR.Name, AName) then
      begin
        Result := SR.Name;
        Exit;
      end;
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
end;

function SettingValue(const ASettings: TStrings; const AKey: string): string;
var
  I: Integer;
begin
  I := ASettings.IndexOfName(AKey);
  if I < 0 then Result := '<absent>'
  else Result := ASettings.ValueFromIndex[I];
end;

procedure LoadModel(const AFileName: string; out AModel: TINIModel);
var
  Ini: TMemIniFile;
  DirText: string;
begin
  if not FileExists(AFileName) then
    raise Exception.Create('Instrument INI not found: ' + AFileName);
  AModel.FileName := ExpandFileName(AFileName);
  AModel.Settings := TStringList.Create;
  AModel.Settings.NameValueSeparator := '=';
  AModel.Settings.CaseSensitive := False;
  AModel.RawLines := TStringList.Create;
  AModel.DuplicateKeys := TStringList.Create;
  AModel.ModelName := ReadInstrumentSection(AFileName, AModel.Settings,
    AModel.RawLines, AModel.DuplicateKeys);
  Ini := TMemIniFile.Create(AFileName);
  try
    AModel.NumDrivers := Ini.ReadInteger('Instrument', 'NumDrivers', -1);
    DirText := Ini.ReadString('Instrument', 'Dir', '');
  finally
    Ini.Free;
  end;
  if (AModel.NumDrivers < 0) or (AModel.NumDrivers > 4096) then
    raise Exception.CreateFmt('Invalid NumDrivers in %s', [AFileName]);
  DirText := StringReplace(DirText, #92, PathDelim, [rfReplaceAll]);
  AModel.ResourceDir := ExpandFileName(
    IncludeTrailingPathDelimiter(ExtractFileDir(AModel.FileName)) + DirText);
end;

procedure FreeModel(var AModel: TINIModel);
begin
  AModel.DuplicateKeys.Free;
  AModel.RawLines.Free;
  AModel.Settings.Free;
end;

procedure CompareMQInstrumentINIFiles(const AFileNames: array of string;
  ADest: TStrings);
var
  Models: TINIModels;
  AllKeys: TStringList;
  I, J, K, Slot, N, MissingIDs, MissingResources: Integer;
  KeyText, ValueText, FirstValue, DriverName, InsFlag, AutoFlag,
    ResourceMatch, ValuesText: string;
  Different: Boolean;
begin
  ADest.Clear;
  if Length(AFileNames) < 2 then
    raise Exception.Create('At least two instrument INI files are required');
  SetLength(Models, Length(AFileNames));
  AllKeys := TStringList.Create;
  try
    AllKeys.Sorted := True;
    AllKeys.Duplicates := dupIgnore;
    AllKeys.CaseSensitive := False;
    for I := 0 to High(AFileNames) do
    begin
      LoadModel(AFileNames[I], Models[I]);
      for J := 0 to Models[I].Settings.Count - 1 do
      begin
        KeyText := Models[I].Settings.Names[J];
        if (KeyText <> '') and (AllKeys.IndexOf(KeyText) < 0) then
          AllKeys.Add(KeyText);
      end;
    end;

    ADest.Add('Format=MQInstrumentINIComparison');
    ADest.Add('ModelCount=' + IntToStr(Length(Models)));
    for I := 0 to High(Models) do
    begin
      ADest.Add('MODEL file=' + QuoteValue(ExtractFileName(Models[I].FileName)) +
        ' name=' + QuoteValue(Models[I].ModelName) +
        ' num_drivers=' + IntToStr(Models[I].NumDrivers) +
        ' resource_dir=' + QuoteValue(Models[I].ResourceDir));
      for J := 0 to Models[I].DuplicateKeys.Count - 1 do
        ADest.Add('DUPLICATE_KEY model=' + QuoteValue(Models[I].ModelName) +
          ' detail=' + QuoteValue(Models[I].DuplicateKeys[J]));
    end;

    for I := 0 to AllKeys.Count - 1 do
    begin
      KeyText := AllKeys[I];
      FirstValue := SettingValue(Models[0].Settings, KeyText);
      Different := False;
      ValuesText := '';
      for J := 0 to High(Models) do
      begin
        ValueText := SettingValue(Models[J].Settings, KeyText);
        if ValueText <> FirstValue then Different := True;
        if J > 0 then ValuesText := ValuesText + ' ';
        ValuesText := ValuesText + 'm' + IntToStr(J) + '=' + QuoteValue(ValueText);
      end;
      if Different then
        ADest.Add('SETTING key=' + QuoteValue(KeyText) + ' ' + ValuesText);
    end;

    for I := 0 to High(Models) do
    begin
      MissingIDs := 0;
      MissingResources := 0;
      for Slot := 0 to Models[I].NumDrivers - 1 do
      begin
        DriverName := SettingValue(Models[I].Settings, 'ID' + IntToStr(Slot));
        InsFlag := SettingValue(Models[I].Settings, 'Ins' + IntToStr(Slot));
        AutoFlag := SettingValue(Models[I].Settings, 'Auto' + IntToStr(Slot));
        if DriverName = '<absent>' then Inc(MissingIDs);
        if DriverName = '<absent>' then ResourceMatch := '<no-id>'
        else ResourceMatch := ResourceExists(Models[I].ResourceDir, DriverName);
        if ResourceMatch = '<not-found>' then Inc(MissingResources);
        ADest.Add('DRIVER model=' + QuoteValue(Models[I].ModelName) +
          ' slot=' + IntToStr(Slot) + ' id=' + QuoteValue(DriverName) +
          ' ins=' + QuoteValue(InsFlag) + ' auto=' + QuoteValue(AutoFlag) +
          ' resource=' + QuoteValue(ResourceMatch));
      end;
      ADest.Add('MODEL_COUNTS model=' + QuoteValue(Models[I].ModelName) +
        ' missing_id_slots=' + IntToStr(MissingIDs) +
        ' missing_resource_files=' + IntToStr(MissingResources) +
        ' duplicate_source_keys=' + IntToStr(Models[I].DuplicateKeys.Count));
    end;
    ADest.Add('ComparisonComplete=True');
  finally
    for K := 0 to High(Models) do
      if Models[K].Settings <> nil then FreeModel(Models[K]);
    AllKeys.Free;
  end;
end;

end.
