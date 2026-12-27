program MIDI_SysEx_Extractor;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untMidiSysExExtract, untSMFScanner;

procedure Help;
begin
  WriteLn('MIDI_SysEx_Extractor - universal Standard MIDI File SysEx extractor');
  WriteLn('Usage: MIDI_SysEx_Extractor <input.mid|input.midi> <empty-output-directory>');
  WriteLn('       MIDI_SysEx_Extractor --help');
  WriteLn;
  WriteLn('Supports Standard MIDI File formats 0, 1 and 2, all tracks, and any manufacturer.');
  WriteLn('Extracts F0 SysEx messages, reconstructs F7 continuations, and preserves');
  WriteLn('standalone F7 escape events. Original event bytes are also saved under events/.');
  WriteLn('Unterminated messages are retained as .partial.syx. No MIDI data is modified.');
end;

var
  Input: TFileStream;
  Info: TSMFInfo;
  Stats: TMidiSysExExtractResult;
  Report: TStringList;
  InputName, OutputDir: string;
  I: Integer;
begin
  try
    if (ParamCount = 1) and ((ParamStr(1) = '--help') or (ParamStr(1) = '-h')) then
    begin
      Help;
      Halt(0);
    end;
    if ParamCount <> 2 then
    begin
      Help;
      Halt(2);
    end;
    InputName := ParamStr(1);
    OutputDir := ParamStr(2);
    if not FileExists(InputName) then
        raise Exception.Create('Input file not found: ' + InputName);
    Input := TFileStream.Create(InputName, fmOpenRead or fmShareDenyNone);
    try
      if not ExtractStandardMIDISysEx(Input, OutputDir, Info, Stats, Report) then
      begin
        for I := 0 to Report.Count - 1 do WriteLn(StdErr, Report[I]);
        raise Exception.Create('MIDI SysEx extraction failed');
      end;
      WriteLn('Input: ', ExpandFileName(InputName));
      WriteLn('SMF format: ', Info.FormatType);
      WriteLn('Tracks: ', Info.TrackCount);
      WriteLn('SysEx events: ', Stats.EventCount);
      WriteLn('Complete messages: ', Stats.CompleteMessageCount);
      WriteLn('Partial messages: ', Stats.PartialMessageCount);
      WriteLn('Standalone F7 escape events: ', Stats.EscapeEventCount);
      WriteLn('Output: ', ExpandFileName(OutputDir));
      WriteLn('Manifest: ', IncludeTrailingPathDelimiter(OutputDir), 'manifest.txt');
    finally
      Input.Free;
      Report.Free;
    end;
  except
    on E: Exception do
    begin
      WriteLn(StdErr, E.ClassName, ': ', E.Message);
      Halt(1);
    end;
  end;
end.
