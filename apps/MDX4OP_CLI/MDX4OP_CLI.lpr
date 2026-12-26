program MDX4OP_CLI;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, TypInfo, untSysExScanner, untSafeFileUtils, untYamaha4OPSysEx;

procedure Help;
begin
  WriteLn('MDX4OP_CLI - Yamaha 4OP SysEx inspection toolkit');
  WriteLn;
  WriteLn('Usage:');
  WriteLn('  MDX4OP_CLI --help');
  WriteLn('  MDX4OP_CLI --info <file>');
  WriteLn('  MDX4OP_CLI --scan-sysex <file>');
  WriteLn('  MDX4OP_CLI --batch <directory>');
  WriteLn('  MDX4OP_CLI --yamaha4op <file>');
  WriteLn;
  WriteLn('Options:');
  WriteLn('  --info           Inspect a file and list embedded SysEx frames.');
  WriteLn('  --scan-sysex     Alias for --info (explicitly names the scan).');
  WriteLn('  --batch          Scan .syx, .mid and .midi files recursively.');
  WriteLn('  --yamaha4op      Inspect Yamaha 4-OP VCED/VMEM and known extensions.');
  WriteLn('  --help, -h       Show this help.');
  WriteLn;
  WriteLn('All commands are read-only. Yamaha-specific VCED/VMEM validation,');
  WriteLn('repair, conversion and batch operations will be added to this CLI');
  WriteLn('through the shared domain layer; they are not silently approximated.');
end;

procedure AnalyzeFile(const FileName: string);
var
  Stream: TFileStream;
  Frames: TSysExFrames;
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
    for I := 0 to High(Frames) do
    begin
      if not Frames[I].Terminated then Status := 'unterminated'
      else if not Frames[I].SevenBitData then Status := 'terminated; non-7-bit payload'
      else Status := 'valid frame boundaries; 7-bit payload';
      WriteLn(Format('  #%d offset=%d length=%d status=%s',
        [I + 1, Frames[I].Offset, Frames[I].Length, Status]));
    end;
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
  if ((ParamStr(1) = '--info') or (ParamStr(1) = '--scan-sysex')) and
     (ParamCount = 2) then
  begin
    AnalyzeFile(ParamStr(2));
    Exit;
  end;
  if (ParamStr(1) = '--batch') and (ParamCount = 2) then
  begin
    if not DirectoryExists(ParamStr(2)) then
      raise Exception.Create('Directory not found: ' + ParamStr(2));
    Files := TStringList.Create;
    try
      FindFilesRecursive(ParamStr(2), '*.syx', Files);
      FindFilesRecursive(ParamStr(2), '*.SYX', Files);
      FindFilesRecursive(ParamStr(2), '*.mid', Files);
      FindFilesRecursive(ParamStr(2), '*.MID', Files);
      FindFilesRecursive(ParamStr(2), '*.midi', Files);
      FindFilesRecursive(ParamStr(2), '*.MIDI', Files);
      WriteLn('Files found: ', Files.Count);
      for I := 0 to Files.Count - 1 do
      begin
        WriteLn;
        AnalyzeFile(Files[I]);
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
