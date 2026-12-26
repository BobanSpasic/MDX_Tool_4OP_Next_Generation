program MDX4OP_CLI;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, TypInfo, untSysExScanner, untSafeFileUtils,
  untYamaha4OPSysEx;

procedure Help;
begin
  WriteLn('MDX4OP_CLI - Yamaha 4OP SysEx inspection toolkit');
  WriteLn;
  WriteLn('Usage:');
  WriteLn('  MDX4OP_CLI --help');
  WriteLn('  MDX4OP_CLI --info <file>');
  WriteLn('  MDX4OP_CLI --scan-sysex <file>');
  WriteLn('  MDX4OP_CLI --yamaha4op <file>');
  WriteLn('  MDX4OP_CLI --batch <directory>');
  WriteLn;
  WriteLn('The tool is read-only. Yamaha-specific repair and conversion will');
  WriteLn('be enabled only after the corresponding safe core operations exist.');
end;

procedure AnalyzeFile(const FileName: string; AYamahaOnly: Boolean);
var
  Stream: TFileStream;
  Frames: TSysExFrames;
  Dumps: TYamaha4OPDumps;
  I: Integer;
  Status: string;
begin
  if not FileExists(FileName) then
    raise Exception.Create('File not found: ' + FileName);
  Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  try
    ScanSysEx(Stream, Frames, True);
    WriteLn('File: ', ExpandFileName(FileName));
    WriteLn('Size: ', Stream.Size);
    WriteLn('SysEx frames: ', Length(Frames));
    if not AYamahaOnly then
      for I := 0 to High(Frames) do
      begin
        if not Frames[I].Terminated then Status := 'unterminated'
        else if not Frames[I].SevenBitData then Status := 'non-7-bit data'
        else Status := 'terminated';
        WriteLn(Format('  Frame #%d offset=%d length=%d: %s',
          [I + 1, Frames[I].Offset, Frames[I].Length, Status]));
      end;

    ScanYamaha4OP(Stream, Dumps, True);
    WriteLn('Recognized Yamaha 4-OP / extension structures: ', Length(Dumps));
    for I := 0 to High(Dumps) do
      WriteLn(Format('  offset=%d format=$%.2x channel=%d declared=%d actual=%d status=%s; %s',
        [Dumps[I].Offset, Dumps[I].FormatByte, Dumps[I].Channel,
         Dumps[I].DeclaredDataLength, Dumps[I].ActualDataLength,
         GetEnumName(TypeInfo(TYamaha4OPParseStatus), Ord(Dumps[I].Status)),
         Dumps[I].Detail]));
  finally
    Stream.Free;
  end;
end;

procedure Run;
var
  Files: TStringList;
  I: Integer;
begin
  if ParamCount = 0 then begin Help; Halt(2); end;
  if (ParamStr(1) = '--help') or (ParamStr(1) = '-h') then
  begin
    Help;
    Exit;
  end;
  if ((ParamStr(1) = '--info') or (ParamStr(1) = '--scan-sysex') or
      (ParamStr(1) = '--yamaha4op')) and (ParamCount = 2) then
  begin
    AnalyzeFile(ParamStr(2), ParamStr(1) = '--yamaha4op');
    Exit;
  end;
  if (ParamStr(1) = '--batch') and (ParamCount = 2) then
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
        AnalyzeFile(Files[I], False);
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
