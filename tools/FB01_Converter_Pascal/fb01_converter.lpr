program fb01_converter;

{$mode ObjFPC}{$H+}

uses
  Classes, SysUtils, untFB01Data, untFB01SysEx, untFB01Convert,
  unt4OPVoice, untYamaha4OPProfiles, untYamaha4OPSysEx, untSMFScanner;

type
  TYamahaSourceVoice = record
    Data: TFB01VMEM;
    Extensions: T4OP_V50_VCED_Params;
    HasACED: Boolean;
    HasACED2: Boolean;
  end;
  TVMEMArray = array of TYamahaSourceVoice;

procedure EnsureSafeOutput(const InputName, OutputName: string);
var
  InPath, OutPath: string;
begin
  InPath := ExpandFileName(InputName);
  OutPath := ExpandFileName(OutputName);
  if CompareText(InPath, OutPath) = 0 then
    raise Exception.Create('Input and output paths must be different; refusing to overwrite the source file.');
  if FileExists(OutPath) then
    raise Exception.Create('Output file already exists; refusing to overwrite it: ' + OutPath);
end;

procedure Usage;
begin
  WriteLn('FB-01 Converter (native Free Pascal)');
  WriteLn('  fb01_converter --from-fb01 <input.fb1|input.syx|input.mid> <output.vmm|output.syx> [tx81z|dx21|dx11|v50]');
  WriteLn('  fb01_converter --to-fb01   <input.tfi|input.vgi|input.vmm|input.syx|input.mid> <output.fb1|output.syx> [tx81z|dx21|dx11|v50]');
  WriteLn('  fb01_converter --to-4op     <input.tfi|input.vgi> <output.vmm|output.syx> [tx81z|dx21|dx11|v50]');
  WriteLn('  fb01_converter --help');
  WriteLn;
  WriteLn('Raw .fb1 files contain 64-byte voices; raw .vmm files contain 128-byte Yamaha 4OP records.');
  WriteLn('A SysEx FB-01 bank contains 48 voices. FB-01 SysEx output supports one voice or a complete 48-voice bank.');
end;

function ParseTarget(const S: string; out Model: TYamaha4OPModel): Boolean;
begin
  Result := True;
  if SameText(S, 'dx21') then Model := ymDX21
  else if SameText(S, 'dx11') then Model := ymDX11
  else if SameText(S, 'v50') then Model := ymV50
  else if SameText(S, 'tx81z') or (S = '') then Model := ymTX81Z
  else Result := False;
end;

function TargetToConverterModel(Model: TYamaha4OPModel): TFB01TargetModel;
begin
  case Model of
    ymDX21: Result := ftmDX21;
    ymDX11: Result := ftmDX11;
    ymV50: Result := ftmV50;
  else
    Result := ftmTX81Z;
  end;
end;

function ExtractSMFSysEx(AInput: TMemoryStream; out AData: TMemoryStream;
  out ErrorText: string): Boolean;
var
  Info: TSMFInfo;
  Events: TSMFSysExEvents;
  E: TSMFSysExEvent;
  Frame: TMemoryStream;
  I: Integer;
begin
  Result := False;
  ErrorText := '';
  AData := TMemoryStream.Create;
  Frame := nil;
  try
    ScanStandardMIDI(AInput, Info, Events);
    if (not Info.IsStandardMIDI) or (Info.Warning <> '') then
    begin
      ErrorText := 'Input is not a valid Standard MIDI File: ' + Info.Warning;
      Exit;
    end;
    for I := 0 to High(Events) do
    begin
      E := Events[I];
      if E.StatusByte = $F0 then
      begin
        if Frame <> nil then
        begin
          Frame.Free;
          Frame := nil;
        end;
        Frame := TMemoryStream.Create;
        Frame.WriteByte($F0);
        AInput.Position := E.DataOffset;
        if E.DataLength > 0 then Frame.CopyFrom(AInput, E.DataLength);
        if E.Terminated then
        begin
          Frame.Position := 0;
          AData.CopyFrom(Frame, 0);
          FreeAndNil(Frame);
        end;
      end
      else if (E.StatusByte = $F7) and (Frame <> nil) then
      begin
        AInput.Position := E.DataOffset;
        if E.DataLength > 0 then Frame.CopyFrom(AInput, E.DataLength);
        if E.Terminated then
        begin
          Frame.Position := 0;
          AData.CopyFrom(Frame, 0);
          FreeAndNil(Frame);
        end;
      end;
    end;
    if Frame <> nil then
      ErrorText := 'MIDI file contains an unterminated SysEx sequence; incomplete data was ignored';
    Result := AData.Size > 0;
    if not Result and (ErrorText = '') then
      ErrorText := 'No complete SysEx messages were found in the MIDI file';
    AData.Position := 0;
  finally
    Frame.Free;
    if not Result then FreeAndNil(AData);
  end;
end;

procedure AddVMEM(var Items: TVMEMArray; const V: TFB01VMEM;
  const Extensions: T4OP_V50_VCED_Params; AHasACED, AHasACED2: Boolean);
var N: Integer;
begin
  N := Length(Items);
  SetLength(Items, N + 1);
  Items[N].Data := V;
  Items[N].Extensions := Extensions;
  Items[N].HasACED := AHasACED;
  Items[N].HasACED2 := AHasACED2;
end;

procedure AddFBVoice(var Items: TFB01VoiceArray; const V: TFB01Voice);
var N: Integer;
begin
  N := Length(Items);
  SetLength(Items, N + 1);
  Items[N] := V;
end;

procedure ParamsToVMEM(const P: T4OP_V50_VMEM_Params; out V: TFB01VMEM);
var I: Integer;
begin
  for I := 0 to 72 do V[I] := P.VMEM.params[I];
  for I := 0 to 10 do V[73 + I] := P.AMEM.params[I];
  for I := 0 to 43 do V[84 + I] := P.AMEM3.params[I];
end;

function Load4OPVMEM(const FileName: string; Model: TYamaha4OPModel;
  out Items: TVMEMArray; Report: TStrings; out ErrorText: string): Boolean;
var
  S, MidiData: TMemoryStream;
  Dumps: TYamaha4OPDumps;
  D: TYamaha4OPDump;
  I, J: Integer;
  V: TFB01VMEM;
  C: T4OPVoiceContainer;
  P: T4OP_V50_VMEM_Params;
  FullParams: T4OP_V50_VCED_Params;
  EmptyParams: T4OP_V50_VCED_Params;
  BundleStart: Int64;
begin
  Result := False;
  ErrorText := '';
  SetLength(Items, 0);
  FillChar(EmptyParams, SizeOf(EmptyParams), 0);
  if not FileExists(FileName) then begin ErrorText := 'Input file not found'; Exit end;
  S := TMemoryStream.Create;
  try
    S.LoadFromFile(FileName);
    if SameText(ExtractFileExt(FileName), '.mid') then
    begin
      // Standard MIDI SysEx events are assembled into ordinary F0..F7 frames.
      if not ExtractSMFSysEx(S, MidiData, ErrorText) then Exit;
      S.Free;
      S := MidiData;
    end;
    if SameText(ExtractFileExt(FileName), '.syx') or SameText(ExtractFileExt(FileName), '.mid') then
    begin
      ScanYamaha4OP(S, Dumps, True);
      BundleStart := 0;
      for I := 0 to High(Dumps) do
      begin
        D := Dumps[I];
        if D.Status <> ypsValid then Continue;
        if D.Kind = ydkVMEM then
        begin
          for J := 0 to 31 do
          begin
            S.Position := D.Offset + 6 + J * 128;
            S.ReadBuffer(V[0], SizeOf(V));
            AddVMEM(Items, V, EmptyParams, False, False);
          end;
        end
        else if D.Kind = ydkVCED then
        begin
          C := T4OPVoiceContainer.Create;
          try
            C.Model := Model;
            if C.Load_Voice_FromStream(S, BundleStart) then
            begin
              P := C.Get_VMEM_Params;
              ParamsToVMEM(P, V);
              FullParams := C.Get_VCED_Params;
              AddVMEM(Items, V, FullParams, C.HasACED, C.HasACED2);
            end
            else if Report <> nil then
              Report.Add(Format('Could not decode VCED voice at source offset %d', [D.Offset]));
          finally
            C.Free;
          end;
          BundleStart := D.Offset + D.FrameLength;
        end;
      end;
      if Length(Items) = 0 then
        ErrorText := 'No valid Yamaha 4OP VCED or VMEM records found';
    end
    else
    begin
      if (S.Size = 0) or ((S.Size mod 128) <> 0) then
      begin
        ErrorText := Format('Raw Yamaha 4OP VMEM file must be a non-empty multiple of 128 bytes; size=%d', [S.Size]);
        Exit;
      end;
      S.Position := 0;
      while S.Position < S.Size do
      begin
        S.ReadBuffer(V[0], SizeOf(V));
        AddVMEM(Items, V, EmptyParams, False, False);
      end;
    end;
    Result := Length(Items) > 0;
  finally
    S.Free;
  end;
end;

function LoadTFIOrVGI(const FileName: string; out Voice: TFB01Voice;
  out ErrorText: string): Boolean;
var S: TMemoryStream; Data: TBytes;
begin
  Result := False;
  ErrorText := '';
  if not FileExists(FileName) then begin ErrorText := 'Input file not found'; Exit end;
  S := TMemoryStream.Create;
  try
    S.LoadFromFile(FileName);
    SetLength(Data, S.Size);
    S.Position := 0;
    if S.Size > 0 then S.ReadBuffer(Data[0], S.Size);
    if SameText(ExtractFileExt(FileName), '.tfi') then
      Result := FB01FromTFI(Data, FileName, Voice, ErrorText)
    else if SameText(ExtractFileExt(FileName), '.vgi') then
      Result := FB01FromVGI(Data, FileName, Voice, ErrorText)
    else
      ErrorText := 'Expected a .tfi or .vgi file';
  finally
    S.Free;
  end;
end;

procedure AppendYamahaVoice(const V: TFB01VMEM; Model: TYamaha4OPModel;
  Output: TMemoryStream);
var
  S, Frame: TMemoryStream;
  C: T4OPVoiceContainer;
  Policy: TYamaha4OPExtensionPolicy;
begin
  S := TMemoryStream.Create;
  Frame := TMemoryStream.Create;
  C := T4OPVoiceContainer.Create;
  try
    S.WriteBuffer(V[0], SizeOf(V));
    S.Position := 0;
    if not C.Load_VMEM_FromStream(S, 0) then
      raise Exception.Create('Could not load converted Yamaha 4OP VMEM voice');
    C.Model := Model;
    Policy := GetExtensionPolicy(Model);
    C.HasACED := Policy.HasACED;
    C.HasACED2 := Policy.HasACED2;
    C.HasACED3 := Policy.HasACED3;
    C.SysExVoiceToStream(1, Frame);
    Frame.Position := 0;
    Output.CopyFrom(Frame, 0);
  finally
    C.Free;
    Frame.Free;
    S.Free;
  end;
end;

function RunFromFB01(const InputName, OutputName: string; Model: TYamaha4OPModel): Boolean;
var
  Voices: TFB01VoiceArray;
  Infos: TFB01DumpInfos;
  V: TFB01VMEM;
  I: Integer;
  ErrorText: string;
  Input, MidiData: TMemoryStream;
  Output: TMemoryStream;
  Report, VoiceReport: TStringList;
begin
  Result := False;
  if SameText(ExtractFileExt(InputName), '.syx') or SameText(ExtractFileExt(InputName), '.mid') then
  begin
    Input := TMemoryStream.Create;
    try
      Input.LoadFromFile(InputName);
      if SameText(ExtractFileExt(InputName), '.mid') then
      begin
        if not ExtractSMFSysEx(Input, MidiData, ErrorText) then
          raise Exception.Create(ErrorText);
        Input.Free;
        Input := MidiData;
      end;
      if not FB01ParseSysEx(Input, Voices, Infos, ErrorText) then
        raise Exception.Create(ErrorText);
    finally Input.Free end;
  end
  else if not FB01LoadRaw(InputName, Voices, ErrorText) then
    raise Exception.Create(ErrorText);

  if Length(Voices) = 0 then raise Exception.Create('No FB-01 voices found');
  Output := TMemoryStream.Create;
  Report := TStringList.Create;
  VoiceReport := TStringList.Create;
  try
    if SameText(ExtractFileExt(OutputName), '.vmm') then
    begin
      for I := 0 to High(Voices) do
      begin
        if not FB01To4OPVMEM(Voices[I], TargetToConverterModel(Model), V, VoiceReport) then
          raise Exception.Create('FB-01 to 4OP conversion failed');
        Report.Add('FB-01 voice ' + IntToStr(I + 1) + ':');
        Report.AddStrings(VoiceReport);
        Output.WriteBuffer(V[0], SizeOf(V));
      end;
    end
    else if SameText(ExtractFileExt(OutputName), '.syx') then
    begin
      for I := 0 to High(Voices) do
      begin
        if not FB01To4OPVMEM(Voices[I], TargetToConverterModel(Model), V, VoiceReport) then
          raise Exception.Create('FB-01 to 4OP conversion failed');
        Report.Add('FB-01 voice ' + IntToStr(I + 1) + ':');
        Report.AddStrings(VoiceReport);
        AppendYamahaVoice(V, Model, Output);
      end;
    end
    else
      raise Exception.Create('Output extension must be .vmm or .syx');
    Output.SaveToFile(OutputName);
    for I := 0 to Report.Count - 1 do WriteLn(Report[I]);
    WriteLn(Format('Converted %d FB-01 voice(s) to %s.', [Length(Voices), ModelName(Model)]));
    Result := True;
  finally
    VoiceReport.Free;
    Report.Free;
    Output.Free;
  end;
end;

function RunToFB01(const InputName, OutputName: string; Model: TYamaha4OPModel): Boolean;
var
  VMEMs: TVMEMArray;
  Voices: TFB01VoiceArray;
  I: Integer;
  ErrorText: string;
  Report, VoiceReport: TStringList;
  Output: TMemoryStream;
  ImportedVoice: TFB01Voice;
begin
  Result := False;
  Report := TStringList.Create;
  VoiceReport := TStringList.Create;
  Output := TMemoryStream.Create;
  try
    if SameText(ExtractFileExt(InputName), '.tfi') or SameText(ExtractFileExt(InputName), '.vgi') then
    begin
      if not LoadTFIOrVGI(InputName, ImportedVoice, ErrorText) then
        raise Exception.Create(ErrorText);
      SetLength(Voices, 1);
      Voices[0] := ImportedVoice;
      Report.Add('Imported native ' + UpperCase(Copy(ExtractFileExt(InputName), 2, 3)) + ' source.');
    end
    else
    begin
      if not Load4OPVMEM(InputName, Model, VMEMs, nil, ErrorText) then
        raise Exception.Create(ErrorText);
      SetLength(Voices, Length(VMEMs));
      for I := 0 to High(VMEMs) do
      begin
        if not FourOPVMEMToFB01Ex(VMEMs[I].Data, TargetToConverterModel(Model),
          VMEMs[I].Extensions, VMEMs[I].HasACED, VMEMs[I].HasACED2,
          Voices[I], VoiceReport) then
          raise Exception.Create('Yamaha 4OP to FB-01 conversion failed at voice ' + IntToStr(I + 1));
        Report.Add('Yamaha 4OP voice ' + IntToStr(I + 1) + ':');
        Report.AddStrings(VoiceReport);
      end;
    end;

    if SameText(ExtractFileExt(OutputName), '.fb1') then
    begin
      for I := 0 to High(Voices) do Output.WriteBuffer(Voices[I].Data[0], FB01_VOICE_SIZE);
    end
    else if SameText(ExtractFileExt(OutputName), '.syx') then
    begin
      if Length(Voices) = FB01_BANK_VOICES then
      begin
        if not FB01WriteBank0SysEx(Voices, 0, Output, ErrorText) then
          raise Exception.Create(ErrorText);
      end
      else if Length(Voices) = 1 then
      begin
        if not FB01WriteVoiceSysEx(Voices[0], 0, 0, Output, ErrorText) then
          raise Exception.Create(ErrorText);
      end
      else
        raise Exception.Create('FB-01 SysEx output requires exactly one voice or a complete 48-voice bank; use .fb1 for other counts');
    end
    else
      raise Exception.Create('Output extension must be .fb1 or .syx');

    Output.SaveToFile(OutputName);
    for I := 0 to Report.Count - 1 do WriteLn(Report[I]);
    WriteLn(Format('Converted %d source voice(s) to FB-01.', [Length(Voices)]));
    Result := True;
  finally
    Output.Free;
    VoiceReport.Free;
    Report.Free;
  end;
end;

function RunTo4OP(const InputName, OutputName: string; Model: TYamaha4OPModel): Boolean;
var
  Voice: TFB01Voice;
  V: TFB01VMEM;
  ErrorText: string;
  Report: TStringList;
  Output: TMemoryStream;
begin
  Result := False;
  if not LoadTFIOrVGI(InputName, Voice, ErrorText) then raise Exception.Create(ErrorText);
  Report := TStringList.Create;
  Output := TMemoryStream.Create;
  try
    if not FB01To4OPVMEM(Voice, TargetToConverterModel(Model), V, Report) then
      raise Exception.Create('TFI/VGI to Yamaha 4OP conversion failed');
    if SameText(ExtractFileExt(OutputName), '.vmm') then
      Output.WriteBuffer(V[0], SizeOf(V))
    else if SameText(ExtractFileExt(OutputName), '.syx') then
      AppendYamahaVoice(V, Model, Output)
    else
      raise Exception.Create('Output extension must be .vmm or .syx');
    Output.SaveToFile(OutputName);
    WriteLn(Report.Text);
    WriteLn('Converted TFI/VGI voice to ' + ModelName(Model) + '.');
    Result := True;
  finally
    Output.Free;
    Report.Free;
  end;
end;

var
  Command, InputName, OutputName, ModelArg: string;
  Model: TYamaha4OPModel;
begin
  if (ParamCount = 0) or (ParamStr(1) = '--help') or (ParamStr(1) = '-h') then
  begin
    Usage;
    Halt(0);
  end;
  if ParamCount < 3 then
  begin
    Usage;
    Halt(2);
  end;
  Command := ParamStr(1);
  InputName := ParamStr(2);
  OutputName := ParamStr(3);
  ModelArg := '';
  if ParamCount >= 4 then ModelArg := ParamStr(4);
  if not ParseTarget(ModelArg, Model) then
  begin
    WriteLn(StdErr, 'Unknown target model: ', ModelArg);
    Halt(2);
  end;
  try
    EnsureSafeOutput(InputName, OutputName);
    if Command = '--from-fb01' then RunFromFB01(InputName, OutputName, Model)
    else if Command = '--to-fb01' then RunToFB01(InputName, OutputName, Model)
    else if Command = '--to-4op' then RunTo4OP(InputName, OutputName, Model)
    else
    begin
      Usage;
      Halt(2);
    end;
  except
    on E: Exception do
    begin
      WriteLn(StdErr, E.Message);
      Halt(1);
    end;
  end;
end.
