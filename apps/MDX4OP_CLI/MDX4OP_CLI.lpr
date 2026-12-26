program MDX4OP_CLI;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, TypInfo, untSysExScanner, untSafeFileUtils,
  untYamaha4OPSysEx, untYamaha4OPValidation;

procedure Help;
begin
  WriteLn('MDX4OP_CLI - Yamaha 4OP SysEx inspection toolkit');
  WriteLn;
  WriteLn('Usage:');
  WriteLn('  MDX4OP_CLI --help');
  WriteLn('  MDX4OP_CLI --info <file>');
  WriteLn('  MDX4OP_CLI --scan-sysex <file>');
  WriteLn('  MDX4OP_CLI --yamaha4op <file>');
  WriteLn('  MDX4OP_CLI --validate-v50 <file>');
  WriteLn('  MDX4OP_CLI --batch <directory>');
  WriteLn;
  WriteLn('--validate-v50 applies the V50 reference ranges to VCED payloads.');
  WriteLn('Do not use it as a TX81Z or DX11 range validator.');
  WriteLn('All commands are read-only.');
end;

procedure AnalyzeFile(const FileName: string; AYamahaOnly, AValidateV50: Boolean);
var
  Stream: TFileStream;
  Frames: TSysExFrames;
  Dumps: TYamaha4OPDumps;
  Report: TStringList;
  I, J: Integer;
  Status: string;
  IsValid: Boolean;
begin
  if not FileExists(FileName) then
    raise Exception.Create('File not found: ' + FileName);
  Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  Report := TStringList.Create;
  try
    ScanSysEx(Stream, Frames, True);
    WriteLn('File: ', ExpandFileName(FileName));
    WriteLn('Size: ', Stream.Size);
    if not AYamahaOnly then
    begin
      WriteLn('SysEx frames: ', Length(Frames));
      for I := 0 to High(Frames) do
      begin
        if not Frames[I].Terminated then Status := 'unterminated'
        else if not Frames[I].SevenBitData then Status := 'non-7-bit data'
        else Status := 'terminated';
        WriteLn(Format('  Frame #%d offset=%d length=%d: %s',
          [I + 1, Frames[I].Offset, Frames[I].Length, Status]));
      end;
    end;

    ScanYamaha4OP(Stream, Dumps, True);
    WriteLn('Recognized Yamaha 4-OP / extension structures: ', Length(Dumps));
    for I := 0 to High(Dumps) do
    begin
      WriteLn(Format('  offset=%d format=$%.2x channel=%d declared=%d actual=%d status=%s; %s',
        [Dumps[I].Offset, Dumps[I].FormatByte, Dumps[I].Channel,
         Dumps[I].DeclaredDataLength, Dumps[I].ActualDataLength,
         GetEnumName(TypeInfo(TYamaha4OPParseStatus), Ord(Dumps[I].Status)),
         Dumps[I].Detail]));
      if AValidateV50 and (Dumps[I].Kind = ydkVCED) and
         (Dumps[I].Status = ypsValid) then
      begin
        Report.Clear;
        IsValid := ValidateV50VCEDStream(Stream, Dumps[I].Offset, Report);
        if IsValid then WriteLn('    V50 VCED parameter ranges: OK')
        else
        begin
          WriteLn('    V50 VCED parameter range warnings:');
          for J := 0 to Report.Count - 1 do WriteLn('      ', Report[J]);
        end;
      end;
    end;
  finally
    Report.Free;
    Stream.Free;
  end;
end;

procedure Run;
var
  Files: TStringList;
  I: Integer;
  Command: string;
begin
  if ParamCount = 0 then begin Help; Halt(2); end;
  Command := ParamStr(1);
  if (Command = '--help') or (Command = '-h') then
  begin
    Help;
    Exit;
  end;
  if ((Command = '--info') or (Command = '--scan-sysex') or
      (Command = '--yamaha4op') or (Command = '--validate-v50')) and
      (ParamCount = 2) then
  begin
    AnalyzeFile(ParamStr(2), Command = '--yamaha4op',
      Command = '--validate-v50');
    Exit;
  end;
  if (Command = '--batch') and (ParamCount = 2) then
  begin
    if not DirectoryExists(ParamStr(2)) then
      raise Exception.Create('Directory not found: ' + ParamStr(2));
    Files := TStringList.Create;
    try
      FindFilesRecursive(ParamStr(2), '*.syx', Files);
      FindFilesRecursive(ParamStr(2), '*.mid', Files);
      FindFilesRecursive(ParamStr(2), '*.midi', Files);
      WriteLn('Files found: ', Files.Count);
      for I := 0 to Files.Count - 1 do
      begin
        WriteLn;
        AnalyzeFile(Files[I], False, False);
      end;
    finally
      Files.Free;
    end;
    Exit;
  end;
  Help;
  Halt(2);
end;

begin
  try
    Run;
  except
    on E: Exception do
    begin
      WriteLn(StdErr, E.ClassName, ': ', E.Message);
      Halt(1);
    end;
  end;
end.
