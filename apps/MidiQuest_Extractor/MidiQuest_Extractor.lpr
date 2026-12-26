program MidiQuest_Extractor;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untContainerScanner, untSysExScanner;

procedure WriteChunk(AInput: TStream; const C: TContainerChunk;
  const AOutputDir: string; AIndex: Integer);
var
  OutStream: TFileStream;
  Name: string;
begin
  if C.DataSize <= 0 then Exit;
  ForceDirectories(AOutputDir);
  Name := IncludeTrailingPathDelimiter(AOutputDir) +
    Format('chunk_%4.4d_%s.bin', [AIndex, IntToHex(C.Offset, 8) + '_' + String(C.ID)]);
  OutStream := TFileStream.Create(Name, fmCreate);
  try
    AInput.Position := C.DataOffset;
    OutStream.CopyFrom(AInput, C.DataSize);
  finally
    OutStream.Free;
  end;
end;

procedure Run;
var
  InputName, OutputDir, OutName: string;
  Input: TFileStream;
  Chunks: TContainerChunks;
  Frames: TSysExFrames;
  Manifest: TStringList;
  I: Integer;
  ScanOnly: Boolean;
  SysExOut: TFileStream;
  RawOut: TFileStream;
begin
  ScanOnly := (ParamCount >= 2) and (ParamStr(1) = '--scan-only');
  if ScanOnly then InputName := ParamStr(2)
  else if ParamCount >= 2 then
  begin
    InputName := ParamStr(1);
    OutputDir := ParamStr(2);
  end
  else
  begin
    WriteLn('MidiQuest_Extractor <input-file> <output-directory>');
    WriteLn('MidiQuest_Extractor --scan-only <input-file>');
    Halt(2);
  end;

  if not FileExists(InputName) then
  begin
    WriteLn(StdErr, 'Input file not found: ', InputName);
    Halt(2);
  end;

  Input := TFileStream.Create(InputName, fmOpenRead or fmShareDenyNone);
  Manifest := TStringList.Create;
  try
    ScanChunkContainers(Input, Chunks);
    ScanSysEx(Input, Frames, True);
    if not ScanOnly then
    begin
      ForceDirectories(IncludeTrailingPathDelimiter(OutputDir) + 'raw');
      RawOut := TFileStream.Create(IncludeTrailingPathDelimiter(OutputDir) +
        'raw' + PathDelim + 'original_container.bin', fmCreate);
      try
        Input.Position := 0;
        RawOut.CopyFrom(Input, Input.Size);
      finally
        RawOut.Free;
      end;
    end;
    Manifest.Add('MidiQuest/container forensic extraction report');
    Manifest.Add('Input=' + ExpandFileName(InputName));
    Manifest.Add('Size=' + IntToStr(Input.Size));
    Manifest.Add('ContainerChunks=' + IntToStr(Length(Chunks)));
    Manifest.Add('SysExFrames=' + IntToStr(Length(Frames)));
    if not ScanOnly then Manifest.Add('OriginalCopy=raw/original_container.bin');
    Manifest.Add('');
    for I := 0 to High(Chunks) do
    begin
      Manifest.Add(Format('CHUNK %d ID="%s" offset=%d data_offset=%d size=%d parent=%d depth=%d container=%s warning="%s"',
        [I, String(Chunks[I].ID), Chunks[I].Offset, Chunks[I].DataOffset,
         Chunks[I].DataSize, Chunks[I].ParentIndex, Chunks[I].Depth,
         BoolToStr(Chunks[I].IsContainer, True), Chunks[I].Warning]));
      if not ScanOnly then
        WriteChunk(Input, Chunks[I], IncludeTrailingPathDelimiter(OutputDir) + 'chunks', I);
    end;
    Manifest.Add('');
    for I := 0 to High(Frames) do
    begin
      Manifest.Add(Format('SYSEX %d offset=%d length=%d terminated=%s seven_bit_data=%s',
        [I, Frames[I].Offset, Frames[I].Length,
         BoolToStr(Frames[I].Terminated, True),
         BoolToStr(Frames[I].SevenBitData, True)]));
      if not ScanOnly then
      begin
        ForceDirectories(IncludeTrailingPathDelimiter(OutputDir) + 'sysex');
        OutName := IncludeTrailingPathDelimiter(OutputDir) + 'sysex' +
          PathDelim + Format('sysex_%4.4d_%s.syx',
          [I, IntToHex(Frames[I].Offset, 8)]);
        SysExOut := TFileStream.Create(OutName, fmCreate);
        try
          Input.Position := Frames[I].Offset;
          SysExOut.CopyFrom(Input, Frames[I].Length);
        finally
          SysExOut.Free;
        end;
      end;
    end;
    if not ScanOnly then
    begin
      ForceDirectories(OutputDir);
      Manifest.SaveToFile(IncludeTrailingPathDelimiter(OutputDir) + 'manifest.txt');
      WriteLn('Extracted ', Length(Frames), ' SysEx frame(s), inspected ',
        Length(Chunks), ' chunk(s).');
    end
    else
      WriteLn(Manifest.Text);
  finally
    Manifest.Free;
    Input.Free;
  end;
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
