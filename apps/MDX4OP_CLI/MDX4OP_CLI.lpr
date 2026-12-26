program MDX4OP_CLI;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untSysExScanner;

procedure Help;
begin
  WriteLn('MDX4OP_CLI - Yamaha 4OP SysEx inspection toolkit');
  WriteLn('Usage: MDX4OP_CLI [--info] <file>');
  WriteLn('       MDX4OP_CLI --scan-sysex <file>');
  WriteLn('The initial generation reports generic SysEx frame boundaries.');
  WriteLn('Yamaha 4OP-specific validation and conversion are being migrated into');
  WriteLn('the shared domain layer; this command never modifies input files.');
end;

procedure Run;
var
  FileName: string;
  Stream: TFileStream;
  Frames: TSysExFrames;
  I: Integer;
begin
  if ParamCount = 0 then begin Help; Exit; end;
  if (ParamStr(1) = '--help') or (ParamStr(1) = '-h') then begin Help; Exit; end;
  if ParamCount = 1 then FileName := ParamStr(1)
  else if (ParamStr(1) = '--info') or (ParamStr(1) = '--scan-sysex') then
    FileName := ParamStr(2)
  else begin Help; Halt(2); end;
  if not FileExists(FileName) then raise Exception.Create('File not found: ' + FileName);
  Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  try
    ScanSysEx(Stream, Frames, True);
    WriteLn('File: ', ExpandFileName(FileName));
    WriteLn('Size: ', Stream.Size);
    WriteLn('SysEx frames: ', Length(Frames));
    for I := 0 to High(Frames) do
      WriteLn(Format('%d: offset=%d length=%d terminated=%s seven-bit=%s',
        [I, Frames[I].Offset, Frames[I].Length,
         BoolToStr(Frames[I].Terminated, True),
         BoolToStr(Frames[I].SevenBitData, True)]));
  finally Stream.Free; end;
end;

begin
  try Run;
  except on E: Exception do begin WriteLn(StdErr, E.Message); Halt(1); end; end;
end.
