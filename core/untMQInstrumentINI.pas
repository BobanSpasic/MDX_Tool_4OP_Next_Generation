unit untMQInstrumentINI;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

procedure InspectMQInstrumentINI(const AFileName: string; ADest: TStrings);

implementation

uses IniFiles, StrUtils;

procedure InspectMQInstrumentINI(const AFileName: string; ADest: TStrings);
var
  Ini: TMemIniFile;
  ModelName, DriverName: string;
  DriverCount, I, PresentIDs, MissingIDs: Integer;
  HasIns, HasAuto, InInstrument: Boolean;\n  Lines, SeenIDs, Duplicates: TStringList;\n  LineText, KeyText, ValueText: string;\n  EqPos, LineNo, DuplicateCount: Integer;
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

    PresentIDs := 0;
    MissingIDs := 0;
    for I := 0 to DriverCount - 1 do
    begin
      DriverName := Ini.ReadString('Instrument', 'ID' + IntToStr(I), '');
      HasIns := Ini.ValueExists('Instrument', 'Ins' + IntToStr(I));
      HasAuto := Ini.ValueExists('Instrument', 'Auto' + IntToStr(I));
      if DriverName = '' then
      begin
        Inc(MissingIDs);
        ADest.Add(Format('DRIVER %d MISSING_ID=true', [I]));
      end
      else
      begin
        Inc(PresentIDs);
        ADest.Add(Format('DRIVER %d name="%s" instrument_flag=%s auto_flag=%s',
          [I, DriverName,
           IfThen(HasIns, Ini.ReadString('Instrument', 'Ins' + IntToStr(I), '<empty>'), '<absent>'),
           IfThen(HasAuto, Ini.ReadString('Instrument', 'Auto' + IntToStr(I), '<empty>'), '<absent>')]));
      end;
    end;
    ADest.Add('PresentDriverIDs=' + IntToStr(PresentIDs));
    ADest.Add('MissingDriverIDs=' + IntToStr(MissingIDs));
    if MissingIDs > 0 then
      ADest.Add('Warning=One or more IDn entries are missing inside NumDrivers range');

    ADest.Add('Bitmap=' + Ini.ReadString('Instrument', 'Bitmap', ''));
    ADest.Add('NumGroups=' + Ini.ReadString('Instrument', 'NumGroups', ''));
    ADest.Add('Version=' + Ini.ReadString('Instrument', 'Version', ''));
  finally
    Ini.Free;
  end;
end;

end.
