unit untMidiSysExExtract;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils, untSMFScanner;

type
  TMidiSysExExtractResult = record
    EventCount: Integer;
    CompleteMessageCount: Integer;
    PartialMessageCount: Integer;
    EscapeEventCount: Integer;
  end;

function ExtractStandardMIDISysEx(AInput: TStream; const AOutputDir: string;
  out AInfo: TSMFInfo; out AResult: TMidiSysExExtractResult;
  out AReport: TStringList): Boolean;

implementation

function DirectoryIsEmpty(const APath: string): Boolean;
var
  SR: TSearchRec;
  R: Integer;
begin
  Result := True;
  R := FindFirst(IncludeTrailingPathDelimiter(APath) + '*', faAnyFile, SR);
  if R = 0 then
  begin
    repeat
      if (SR.Name <> '.') and (SR.Name <> '..') then
      begin
        Result := False;
        Break;
      end;
    until FindNext(SR) <> 0;
    FindClose(SR);
  end;
end;

procedure CopyPayload(AInput, AOutput: TStream; const E: TSMFSysExEvent);
var
  Buffer: array[0..8191] of Byte;
  Remaining, N: Int64;
begin
  Remaining := E.DataLength;
  AInput.Position := E.DataOffset;
  while Remaining > 0 do
  begin
    if Remaining > SizeOf(Buffer) then N := SizeOf(Buffer)
    else N := Remaining;
    if AInput.Read(Buffer, Integer(N)) <> Integer(N) then
      raise Exception.Create('Unexpected end of MIDI stream while copying SysEx payload');
    AOutput.WriteBuffer(Buffer, Integer(N));
    Dec(Remaining, N);
  end;
end;

procedure SaveEvent(AInput: TStream; const AOutputDir: string;
  const E: TSMFSysExEvent; AIndex: Integer);
var
  S: TFileStream;
  Name: string;
begin
  if E.StatusByte = $F0 then
    Name := Format('event_%.6d_track_%.4d_f0.bin', [AIndex, E.TrackIndex])
  else
    Name := Format('event_%.6d_track_%.4d_f7.bin', [AIndex, E.TrackIndex]);
  S := TFileStream.Create(IncludeTrailingPathDelimiter(AOutputDir) +
    'events' + DirectorySeparator + Name, fmCreate);
  try
    S.WriteByte(E.StatusByte);
    CopyPayload(AInput, S, E);
  finally
    S.Free;
  end;
end;

procedure SaveMessage(AStream: TMemoryStream; const AOutputDir: string;
  AIndex, ATrack: Integer; APartial: Boolean);
var
  Suffix, Name: string;
  F: TFileStream;
begin
  if APartial then Suffix := '.partial.syx' else Suffix := '.syx';
  Name := Format('sysex_%.6d_track_%.4d%s', [AIndex, ATrack, Suffix]);
  F := TFileStream.Create(IncludeTrailingPathDelimiter(AOutputDir) + Name, fmCreate);
  try
    if AStream.Size > 0 then
    begin
      AStream.Position := 0;
      F.CopyFrom(AStream, AStream.Size);
    end;
  finally
    F.Free;
  end;
end;

function ExtractStandardMIDISysEx(AInput: TStream; const AOutputDir: string;
  out AInfo: TSMFInfo; out AResult: TMidiSysExExtractResult;
  out AReport: TStringList): Boolean;
var
  Events: TSMFSysExEvents;
  Pending: TMemoryStream;
  I, Track, MessageIndex: Integer;
  Active: Boolean;
  E: TSMFSysExEvent;
  EventDir: string;
  EventStatus, RawEventName: string;
begin
  Result := False;
  AResult.EventCount := 0;
  AResult.CompleteMessageCount := 0;
  AResult.PartialMessageCount := 0;
  AResult.EscapeEventCount := 0;
  AReport := TStringList.Create;
  Pending := TMemoryStream.Create;
  try
    ScanStandardMIDI(AInput, AInfo, Events);
    if not AInfo.IsStandardMIDI then
    begin
      AReport.Add('ERROR: Input does not contain a supported Standard MIDI File header.');
      Exit;
    end;
    if AInfo.Warning <> '' then
    begin
      AReport.Add('ERROR: ' + AInfo.Warning);
      Exit;
    end;
    if DirectoryExists(AOutputDir) and not DirectoryIsEmpty(AOutputDir) then
    begin
      AReport.Add('ERROR: Output directory must be empty to prevent overwriting existing files.');
      Exit;
    end;
    if not ForceDirectories(AOutputDir) then
    begin
      AReport.Add('ERROR: Unable to create output directory.');
      Exit;
    end;
    EventDir := IncludeTrailingPathDelimiter(AOutputDir) + 'events';
    if not ForceDirectories(EventDir) then
    begin
      AReport.Add('ERROR: Unable to create event directory.');
      Exit;
    end;

    AReport.Add('Format=StandardMIDIFileSysExExtraction');
    AReport.Add(Format('SMFFormat=%d', [AInfo.FormatType]));
    AReport.Add(Format('TrackCount=%d', [AInfo.TrackCount]));
    AReport.Add(Format('Division=%d', [AInfo.Division]));
    AReport.Add(Format('SysExEventCount=%d', [Length(Events)]));
    AReport.Add('Event files contain the original SMF event status byte followed by its exact event payload.');
    AReport.Add('Complete .syx files are reconstructed F0 messages; unterminated messages are saved as .partial.syx.');
    AReport.Add('F7 events without a pending F0 message are preserved as standalone raw escape-event files under events/.');
    AReport.Add('');

    MessageIndex := 0;
    AResult.EventCount := Length(Events);
    for Track := 1 to AInfo.TrackCount do
    begin
      Pending.Clear;
      Active := False;
      for I := 0 to High(Events) do
      begin
        E := Events[I];
        if E.TrackIndex <> Track then Continue;
        if E.StatusByte = $F0 then
        begin
          EventStatus := 'F0';
          RawEventName := Format('events/event_%.6d_track_%.4d_f0.bin', [I + 1, E.TrackIndex]);
        end
        else
        begin
          EventStatus := 'F7';
          RawEventName := Format('events/event_%.6d_track_%.4d_f7.bin', [I + 1, E.TrackIndex]);
        end;
        SaveEvent(AInput, AOutputDir, E, I + 1);
        if E.StatusByte = $F0 then
        begin
          if Active then
          begin
            Inc(MessageIndex);
            SaveMessage(Pending, AOutputDir, MessageIndex, Track, True);
            Inc(AResult.PartialMessageCount);
            AReport.Add(Format('PARTIAL index=%d track=%d reason=new_F0_before_terminator',
              [MessageIndex, Track]));
          end;
          Pending.Clear;
          Pending.WriteByte($F0);
          CopyPayload(AInput, Pending, E);
          Active := not E.Terminated;
          if E.Terminated then
          begin
            Inc(MessageIndex);
            SaveMessage(Pending, AOutputDir, MessageIndex, Track, False);
            Inc(AResult.CompleteMessageCount);
            AReport.Add(Format('SYSEX index=%d track=%d bytes=%d source_event=%d',
              [MessageIndex, Track, Pending.Size, I + 1]));
            Pending.Clear;
          end;
        end
        else if Active then
        begin
          CopyPayload(AInput, Pending, E);
          if E.Terminated then
          begin
            Inc(MessageIndex);
            SaveMessage(Pending, AOutputDir, MessageIndex, Track, False);
            Inc(AResult.CompleteMessageCount);
            AReport.Add(Format('SYSEX index=%d track=%d bytes=%d completed_by_event=%d',
              [MessageIndex, Track, Pending.Size, I + 1]));
            Pending.Clear;
            Active := False;
          end;
        end
        else
        begin
          Inc(AResult.EscapeEventCount);
          AReport.Add(Format('F7_ESCAPE event=%d track=%d payload_bytes=%d',
            [I + 1, Track, E.DataLength]));
        end;
        AReport.Add(Format('EVENT index=%d track=%d status=%s offset=%d payload_bytes=%d terminated=%s seven_bit=%s raw_file=%s',
          [I + 1, Track, EventStatus, E.Offset, E.DataLength,
           BoolToStr(E.Terminated, True), BoolToStr(E.SevenBitData, True), RawEventName]));
      end;
      if Active then
      begin
        Inc(MessageIndex);
        SaveMessage(Pending, AOutputDir, MessageIndex, Track, True);
        Inc(AResult.PartialMessageCount);
        AReport.Add(Format('PARTIAL index=%d track=%d reason=end_of_track bytes=%d',
          [MessageIndex, Track, Pending.Size]));
      end;
    end;

    AReport.Add('');
    AReport.Add(Format('CompleteMessages=%d', [AResult.CompleteMessageCount]));
    AReport.Add(Format('PartialMessages=%d', [AResult.PartialMessageCount]));
    AReport.Add(Format('StandaloneF7EscapeEvents=%d', [AResult.EscapeEventCount]));
    AReport.Add('Note=Manufacturer and instrument identity are not interpreted.');
    AReport.SaveToFile(IncludeTrailingPathDelimiter(AOutputDir) + 'manifest.txt');
    Result := True;
  finally
    Pending.Free;
    if not Result then
    begin
      // Keep diagnostics available to the caller; partial output is not described as complete.
    end;
  end;
end;

end.
