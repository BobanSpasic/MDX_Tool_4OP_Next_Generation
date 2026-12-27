program test_midi_sysex_extract;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untMidiSysExExtract, untSMFScanner;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then raise Exception.Create('FAIL: ' + AMessage);
end;

procedure PutBytes(S: TStream; const B: array of Byte);
var I: Integer;
begin
  for I := 0 to High(B) do S.WriteByte(B[I]);
end;

function LoadBytes(const AFile: string): TBytes;
var S: TMemoryStream;
begin
  S := TMemoryStream.Create;
  try
    S.LoadFromFile(AFile);
    SetLength(Result, S.Size);
    if S.Size > 0 then Move(S.Memory^, Result[0], S.Size);
  finally
    S.Free;
  end;
end;

var
  Source: TMemoryStream;
  Info: TSMFInfo;
  Stats: TMidiSysExExtractResult;
  Report: TStringList;
  OutDir: string;
  B: TBytes;
begin
  Source := TMemoryStream.Create;
  Report := nil;
  OutDir := 'work/midi-sysex-extractor-test';
  try
    ForceDirectories('work');
    // Clean the dedicated test output from any previous local run.
    DeleteFile(OutDir + '/manifest.txt');
    DeleteFile(OutDir + '/sysex_000001_track_0001.syx');
    DeleteFile(OutDir + '/sysex_000002_track_0002.syx');
    DeleteFile(OutDir + '/sysex_000003_track_0003.partial.syx');
    DeleteFile(OutDir + '/events/event_000001_track_0001_f0.bin');
    DeleteFile(OutDir + '/events/event_000002_track_0001_f7.bin');
    DeleteFile(OutDir + '/events/event_000003_track_0001_f7.bin');
    DeleteFile(OutDir + '/events/event_000004_track_0001_f7.bin');
    DeleteFile(OutDir + '/events/event_000005_track_0002_f0.bin');
    DeleteFile(OutDir + '/events/event_000006_track_0003_f0.bin');
    RemoveDir(OutDir + '/events');
    RemoveDir(OutDir);

    // SMF format 1, three tracks:
    // Track 1: F0 start, multiple F7 continuations, standalone F7 escape, EOT.
    // Track 2: independent complete F0 SysEx, EOT.
    // Track 3: unterminated F0 message, EOT.
    PutBytes(Source, [$4D,$54,$68,$64, $00,$00,$00,$06, $00,$01,$00,$03,$00,$60]);
    PutBytes(Source, [$4D,$54,$72,$6B, $00,$00,$00,$17]);
    PutBytes(Source, [$00,$F0,$02,$43,$01]);
    PutBytes(Source, [$00,$F7,$01,$02]);
    PutBytes(Source, [$00,$F7,$02,$03,$F7]);
    PutBytes(Source, [$00,$F7,$02,$7E,$7F]);
    PutBytes(Source, [$00,$FF,$2F,$00]);
    PutBytes(Source, [$4D,$54,$72,$6B, $00,$00,$00,$0A]);
    PutBytes(Source, [$00,$F0,$03,$7E,$00,$F7]);
    PutBytes(Source, [$00,$FF,$2F,$00]);
    // Track 3: unterminated message retained as a partial file.
    PutBytes(Source, [$4D,$54,$72,$6B, $00,$00,$00,$09]);
    PutBytes(Source, [$00,$F0,$02,$43,$01]);
    PutBytes(Source, [$00,$FF,$2F,$00]);
    Source.Position := 0;

    Check(ExtractStandardMIDISysEx(Source, OutDir, Info, Stats, Report),
      'universal extractor accepts a valid format-1 MIDI file');
    Check(Info.FormatType = 1, 'format 1 metadata retained');
    Check(Info.TrackCount = 3, 'all tracks enumerated');
    Check(Stats.EventCount = 6, 'all F0 and F7 events counted');
    Check(Stats.CompleteMessageCount = 2, 'continued and independent messages reconstructed');
    Check(Stats.PartialMessageCount = 1, 'unterminated message is retained as a partial');
    Check(Stats.EscapeEventCount = 1, 'standalone F7 escape event preserved');

    B := LoadBytes(OutDir + '/sysex_000001_track_0001.syx');
    Check((Length(B) = 6) and (B[0] = $F0) and (B[1] = $43) and
      (B[2] = $01) and (B[3] = $02) and (B[4] = $03) and (B[5] = $F7),
      'multiple F7 continuation events are reassembled byte-for-byte');
    B := LoadBytes(OutDir + '/sysex_000002_track_0002.syx');
    Check((Length(B) = 4) and (B[0] = $F0) and (B[1] = $7E) and (B[3] = $F7),
      'independent track SysEx is extracted');
    B := LoadBytes(OutDir + '/events/event_000004_track_0001_f7.bin');
    Check((Length(B) = 3) and (B[0] = $F7) and (B[1] = $7E) and (B[2] = $7F),
      'standalone F7 escape event is preserved exactly');
    B := LoadBytes(OutDir + '/sysex_000003_track_0003.partial.syx');
    Check((Length(B) = 3) and (B[0] = $F0) and (B[1] = $43) and (B[2] = $01),
      'unterminated message is retained without fabricated terminator');
    Check(FileExists(OutDir + '/manifest.txt'), 'manifest is written');
    Check(Pos('raw_file=events/event_000004_track_0001_f7.bin', Report.Text) > 0,
      'manifest links the exact raw F7 event file');
    Check(Pos('CompleteMessages=2', Report.Text) > 0,
      'manifest records complete-message totals');
    Report.Free;
    Report := nil;
    Check(not ExtractStandardMIDISysEx(Source, OutDir, Info, Stats, Report),
      'non-empty output directory is rejected to prevent overwriting');
    Check(Pos('must be empty', Report.Text) > 0,
      'non-empty output rejection is explained');

    // Reuse the now-empty output folder to verify format-2 asynchronous tracks.
    DeleteFile(OutDir + '/manifest.txt');
    DeleteFile(OutDir + '/sysex_000001_track_0001.syx');
    DeleteFile(OutDir + '/sysex_000002_track_0002.syx');
    DeleteFile(OutDir + '/sysex_000003_track_0003.partial.syx');
    DeleteFile(OutDir + '/events/event_000001_track_0001_f0.bin');
    DeleteFile(OutDir + '/events/event_000002_track_0001_f7.bin');
    DeleteFile(OutDir + '/events/event_000003_track_0001_f7.bin');
    DeleteFile(OutDir + '/events/event_000004_track_0001_f7.bin');
    DeleteFile(OutDir + '/events/event_000005_track_0002_f0.bin');
    DeleteFile(OutDir + '/events/event_000006_track_0003_f0.bin');
    RemoveDir(OutDir + '/events');
    RemoveDir(OutDir);
    Report.Free;
    Report := nil;
    Source.Clear;
    PutBytes(Source, [$4D,$54,$68,$64, $00,$00,$00,$06, $00,$02,$00,$02,$00,$60]);
    PutBytes(Source, [$4D,$54,$72,$6B, $00,$00,$00,$0A]);
    PutBytes(Source, [$00,$F0,$03,$43,$01,$F7]);
    PutBytes(Source, [$00,$FF,$2F,$00]);
    PutBytes(Source, [$4D,$54,$72,$6B, $00,$00,$00,$0A]);
    PutBytes(Source, [$00,$F0,$03,$43,$02,$F7]);
    PutBytes(Source, [$00,$FF,$2F,$00]);
    Source.Position := 0;
    Check(ExtractStandardMIDISysEx(Source, OutDir, Info, Stats, Report),
      'format-2 MIDI sequences are extracted');
    Check(Info.FormatType = 2, 'format 2 metadata retained');
    Check(Stats.CompleteMessageCount = 2, 'format-2 tracks are extracted independently');

    // Finally verify the single-track format-0 case through the same API.
    Report.Free;
    Report := nil;
    DeleteFile(OutDir + '/manifest.txt');
    DeleteFile(OutDir + '/sysex_000001_track_0001.syx');
    DeleteFile(OutDir + '/sysex_000002_track_0002.syx');
    DeleteFile(OutDir + '/events/event_000001_track_0001_f0.bin');
    DeleteFile(OutDir + '/events/event_000002_track_0002_f0.bin');
    RemoveDir(OutDir + '/events');
    RemoveDir(OutDir);
    Source.Clear;
    // RIFF/RMID wrapper containing an ordinary format-0 SMF data chunk.
    PutBytes(Source, [$52,$49,$46,$46, $2C,$00,$00,$00, $52,$4D,$49,$44]);
    PutBytes(Source, [$64,$61,$74,$61, $20,$00,$00,$00]);
    PutBytes(Source, [$4D,$54,$68,$64, $00,$00,$00,$06, $00,$00,$00,$01,$00,$60]);
    PutBytes(Source, [$4D,$54,$72,$6B, $00,$00,$00,$0A]);
    PutBytes(Source, [$00,$F0,$03,$43,$00,$F7]);
    PutBytes(Source, [$00,$FF,$2F,$00]);
    Source.Position := 0;
    Check(ExtractStandardMIDISysEx(Source, OutDir, Info, Stats, Report),
      'format-0 MIDI files are extracted');
    Check(Info.FormatType = 0, 'format 0 metadata retained');
    Check(Info.HeaderOffset = 20, 'SMF embedded in RIFF/RMID wrapper is located');
    Check(Stats.CompleteMessageCount = 1, 'format-0 SysEx message extracted');

    WriteLn('All universal MIDI SysEx extraction tests passed.');
  finally
    Report.Free;
    Source.Free;
  end;
end.
