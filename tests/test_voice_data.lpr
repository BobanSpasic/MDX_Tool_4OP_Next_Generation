program test_voice_data;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, unt4OPVoice, untYamaha4OPProfiles, untSafeFileUtils, untSysExScanner,
  untYamaha4OPSysEx, untYamaha4OPIdentify;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then raise Exception.Create('FAIL: ' + AMessage);
end;

procedure CheckSysExRoundTrip(AVoice: T4OPVoiceContainer;
  ASource, AOutput: TMemoryStream; const ALabel: string);
var
  OriginalBytes, ReencodedBytes: array of Byte;
  I: Integer;
begin
  AVoice.SysExVoiceToStream(1, AOutput);
  Check(AOutput.Size = ASource.Size, ALabel + ': complete SysEx frame length');
  SetLength(OriginalBytes, ASource.Size);
  SetLength(ReencodedBytes, AOutput.Size);
  ASource.Position := 0;
  AOutput.Position := 0;
  ASource.ReadBuffer(OriginalBytes[0], Length(OriginalBytes));
  AOutput.ReadBuffer(ReencodedBytes[0], Length(ReencodedBytes));
  for I := 0 to High(OriginalBytes) do
    Check(OriginalBytes[I] = ReencodedBytes[I],
      Format('%s: byte-exact round trip at offset %d', [ALabel, I]));
end;

var
  Voice, Reloaded: T4OPVoiceContainer;
  S, S2: TMemoryStream;
  Hash: string;
  B1, B2: array of Byte;
  P: T4OP_V50_VCED_Params;
  ModelID: TYamaha4OPModelIdentification;
  BankPayload, VoicePayload: TBytes;
  VoiceName: string;
  J: Integer;
  Frames: TSysExFrames;
  Dumps: TYamaha4OPDumps;
  I: Integer;
  B1Byte, B2Byte: Byte;
  Prefix: array[0..5] of Byte;
  OriginalVoiceName: string;
  ValidationReport: TStringList;
begin
  Check(ModelName(ymDX11) = 'Yamaha DX11 / V2',
    'DX11 and V2 are presented as regional names for the same model');
  Check(SizeOf(T4OP_VCED_Params) = 94, 'VCED in-memory record layout');
  Check(SizeOf(T4OP_ACED_Params) = 23, 'ACED record layout');
  Check(SizeOf(T4OP_ACED2_Params) = 10, 'ACED2 record layout');
  Check(SizeOf(T4OP_ACED3_Params) = 20, 'ACED3 record layout');
  Check(SizeOf(T4OP_VMEM_Params) = 73, 'VMEM record layout');
  Check(SizeOf(T4OP_AVMEM_Params) = 11, 'AMEM record layout');
  Check(SizeOf(T4OP_AVMEM3_Params) = 44, 'AMEM3 record layout');

  // Model-specific VCED limits come from the respective Yamaha manuals.
  Check(GetVCEDParameterRange(ymDX21, 3, B1Byte, B2Byte) and
    (B1Byte = 0) and (B2Byte = 15), 'DX21 release rate permits 0..15');
  Check(GetVCEDParameterRange(ymTX81Z, 3, B1Byte, B2Byte) and
    (B1Byte = 1) and (B2Byte = 15), 'TX81Z release rate is 1..15');
  Check(GetVCEDParameterRange(ymDX21, 12, B1Byte, B2Byte) and
    (B1Byte = 0) and (B2Byte = 7), 'DX21 detune is 0..7');
  Check(GetVCEDParameterRange(ymTX81Z, 12, B1Byte, B2Byte) and
    (B1Byte = 0) and (B2Byte = 6), 'TX81Z detune is 0..6');
  Check(not GetVCEDParameterRange(ymTX81Z, 87, B1Byte, B2Byte),
    'TX81Z PEG fields are documented as unused');
  Check(GetVCEDParameterRange(ymDX11, 87, B1Byte, B2Byte) and
    (B1Byte = 0) and (B2Byte = 99), 'DX11 PEG fields are active');
  Check(GetVCEDParameterRange(ymDX21, 87, B1Byte, B2Byte) and
    (B1Byte = 10) and (B2Byte = 99), 'DX21 PEG rate 1 has documented minimum 10');
  Check(GetACEDParameterRange(ymTX81Z, 0, B1Byte, B2Byte) and
    (B1Byte = 0) and (B2Byte = 1), 'TX81Z ACED fixed-frequency switch range');
  Check(GetACEDParameterRange(ymDX11, 3, B1Byte, B2Byte) and
    (B1Byte = 0) and (B2Byte = 7), 'DX11 ACED operator waveform range');
  Check(GetACEDParameterRange(ymDX11, 20, B1Byte, B2Byte) and
    (B1Byte = 0) and (B2Byte = 7), 'DX11 ACED reverb range');
  Check(GetACED2ParameterRange(ymDX11, 2, B1Byte, B2Byte) and
    (B1Byte = 0) and (B2Byte = 100), 'DX11 ACED2 aftertouch pitch bias range');
  Check(not GetACED2ParameterRange(ymTX81Z, 2, B1Byte, B2Byte),
    'ACED2 is not a TX81Z extension');

  ValidationReport := TStringList.Create;
  Voice := T4OPVoiceContainer.Create;
  Reloaded := T4OPVoiceContainer.Create;
  S := TMemoryStream.Create;
  S2 := TMemoryStream.Create;
  try
    // Legacy librarian files may prepend arbitrary identification bytes before
    // the first SysEx message. Keep this compatibility explicit: both the
    // scanner and the original voice loader must locate the actual F0 frame.
    Voice.Model := ymTX81Z;
    Voice.InitVoice;
    Voice.SysExVoiceToStream(1, S);
    OriginalVoiceName := Voice.GetVoiceName;
    Prefix[0] := $4D; Prefix[1] := $51; Prefix[2] := $36;
    Prefix[3] := $00; Prefix[4] := $A5; Prefix[5] := $19;
    S2.Clear;
    S2.WriteBuffer(Prefix[0], SizeOf(Prefix));
    S.Position := 0;
    S2.CopyFrom(S, 0);
    S2.Position := 0;
    ScanSysEx(S2, Frames, True);
    Check((Length(Frames) = 1) and
      (Frames[0].Offset = SizeOf(Prefix)),
      'SysEx scanner skips librarian prefix and reports actual frame offset');
    ScanYamaha4OP(S2, Dumps, True);
    Check((Length(Dumps) = 1) and
      (Dumps[0].Offset = SizeOf(Prefix)) and
      (Dumps[0].Status = ypsValid),
      'Yamaha parser recognizes a valid VCED after librarian prefix');
    Reloaded.Model := ymTX81Z;
    S2.Position := 0;
    Check(Reloaded.Load_Voice_FromStream(S2, 0),
      'legacy voice loader locates VCED after librarian prefix');
    Check(Reloaded.GetVoiceName = OriginalVoiceName,
      'prefixed voice load preserves the original voice name');
    S2.Clear; // Do not let the librarian wrapper contaminate later VMEM tests.

    // Raw VMEM release-rate zero is valid on DX21 and must not be silently
    // normalized to one while decoding. TX81Z must retain the raw value so
    // model-aware validation can report it as out of range.
    S.Clear;
    for I := 0 to 127 do S.WriteByte(0);
    S.Position := 0;
    Voice.Model := ymDX21;
    Check(Voice.Load_VMEM_FromStream(S, 0), 'load zero-valued DX21 VMEM fixture');
    P := Voice.Get_VCED_Params;
    Check((P.VCED.params[3] = 0) and (P.VCED.params[13] = 0) and
      (P.VCED.params[23] = 0) and (P.VCED.params[33] = 0),
      'all four DX21 VMEM release-rate zero values survive decoding');
    // DX21's first PEG rate has a documented minimum of 10; keep that
    // unrelated parameter valid so this assertion isolates release rates.
    P.VCED.params[87] := 10;
    Check(Voice.Set_VCED_Params(P), 'set legal DX21 PEG rate while retaining zero release rates');
    ValidationReport.Clear;
    Check(Voice.CheckMinMax(ValidationReport),
      'DX21 accepts all four release-rate zero values');
    Voice.Model := ymTX81Z;
    ValidationReport.Clear;
    Check(not Voice.CheckMinMax(ValidationReport),
      'TX81Z validation reports raw zero release rates instead of normalizing them');

    Voice.InitVoice;
    P := Voice.Get_VCED_Params;
    P.VCED.params[3] := 0;
    Check(Voice.Set_VCED_Params(P), 'set DX21-compatible zero release rate');
    Voice.Model := ymDX21;
    Check(Voice.CheckMinMax(ValidationReport),
      'DX21 accepts release-rate zero under its documented range');
    Voice.Model := ymTX81Z;
    ValidationReport.Clear;
    Check(not Voice.CheckMinMax(ValidationReport),
      'TX81Z rejects release-rate zero under its documented range');
    Check(ValidationReport.Count > 0, 'TX81Z range violation is reported');
    P := Voice.Get_VCED_Params;
    P.VCED.params[3] := 1;
    P.VCED.params[87] := 127;
    Check(Voice.Set_VCED_Params(P), 'set legal TX81Z release rate and unused PEG byte');
    Check(Voice.CheckMinMax(ValidationReport),
      'TX81Z does not apply PEG semantic ranges to unused fields');
    Voice.Model := ymDX11;
    P.VCED.params[87] := 100;
    Check(Voice.Set_VCED_Params(P), 'set out-of-range DX11 PEG value');
    ValidationReport.Clear;
    Check(not Voice.CheckMinMax(ValidationReport),
      'DX11 rejects PEG value above documented 0..99');
    P.VCED.params[87] := 99;
    Check(Voice.Set_VCED_Params(P), 'restore legal DX11 PEG value');
    ValidationReport.Clear;
    Check(Voice.CheckMinMax(ValidationReport),
      'DX11 accepts documented PEG upper boundary');
    Voice.HasACED := True;
    Voice.HasACED2 := True;
    P.ACED.params[0] := 2;
    Check(Voice.Set_VCED_Params(P), 'set invalid DX11 ACED fixed-frequency switch');
    ValidationReport.Clear;
    Check(not Voice.CheckMinMax(ValidationReport),
      'DX11 rejects ACED fixed-frequency switch above 1');
    P.ACED.params[0] := 1;
    P.ACED2.params[2] := 101;
    Check(Voice.Set_VCED_Params(P), 'set invalid DX11 ACED2 aftertouch bias');
    ValidationReport.Clear;
    Check(not Voice.CheckMinMax(ValidationReport),
      'DX11 rejects ACED2 aftertouch pitch bias above 100');
    P.ACED2.params[2] := 100;
    P.ACED2.params[4] := 127; // reserved: preserved, not semantically guessed
    Check(Voice.Set_VCED_Params(P), 'set legal ACED2 value and arbitrary reserved byte');
    ValidationReport.Clear;
    Check(Voice.CheckMinMax(ValidationReport),
      'DX11 preserves reserved ACED2 bytes without inventing a range');
    Voice.Model := ymDX21;
    P := Voice.Get_VCED_Params;
    P.VCED.params[3] := 0;
    Check(Voice.Set_VCED_Params(P), 'restore DX21 release rate for following tests');
    P.DELAY.Delay_SW := 1;
    P.DELAY.Long_Short := 1;
    P.EFEDS.Preset := 7;
    P.EFEDS.Time := 44;
    P.EFEDS.Balance := 55;
    Check(Voice.Set_VCED_Params(P), 'set explicit DS-55 and YS source values');
    S.Clear;
    Check(Voice.Save_VMEM_ToStream(S), 'voice saves packed VMEM data');
    Check(S.Size = 128, 'combined packed voice record length');
    S.Position := 0;
    Check(Reloaded.Load_VMEM_FromStream(S, 0), 'packed VMEM reloads');
    Check(Reloaded.Save_VMEM_ToStream(S2), 'reloaded voice can be serialized');
    Check(S2.Size = S.Size, 'round-trip output length');
    SetLength(B1, S.Size);
    SetLength(B2, S2.Size);
    S.Position := 0;
    S2.Position := 0;
    S.ReadBuffer(B1[0], Length(B1));
    S2.ReadBuffer(B2[0], Length(B2));
    Check(SameByteArrays(B1, B2), 'VMEM packed data round-trips byte-for-byte');
    Hash := Voice.CalculateHash(3);
    Check(Length(Hash) = 64, 'voice fingerprint is SHA-256 hex');

    Voice.HasACED := True;
    Voice.HasACED2 := True;
    Voice.HasACED3 := True;
    Voice.HasDELAY := True;
    Voice.HasEFEDS := True;

    Voice.Model := ymTX81Z;
    Voice.SysExVoiceToStream(1, S2);
    ScanSysEx(S2, Frames);
    Check(Length(Frames) = 4, 'TX81Z retains ACED, YS EFEDS and DS-55 DELAY alongside VCED');
    ScanYamaha4OP(S2, Dumps, True);
    Check(Length(Dumps) = 4, 'TX81Z extension structure count includes DS-55 and YS blocks');
    Check(Dumps[0].ExtensionID = 'LM  8976AE', 'TX81Z ACED identifier is raw 10-byte ASCII');
    Check(Dumps[0].DeclaredDataLength = 33, 'TX81Z ACED length includes identifier and 23 data bytes');
    Check(Dumps[1].ExtensionID = 'LM  8036EF', 'YS EFEDS retained regardless of selected target profile');
    Check(Dumps[1].DeclaredDataLength = 13, 'YS EFEDS payload length includes ID and three parameters');
    Check(Dumps[2].ExtensionID = 'LM  8054DL', 'DS-55 DELAY retained regardless of selected target profile');
    Check(Dumps[2].DeclaredDataLength = 12, 'DS-55 DELAY payload length includes ID and two parameters');
    Check(Dumps[3].Kind = ydkVCED, 'TX81Z VCED follows all retained extension blocks');
    IdentifyYamaha4OPModel(S2, Dumps, ModelID);
    Check(not ModelID.ModelIdentified,
      'ACED-only voice remains ambiguous because the extension is shared across later 4-OP models');
    Check(ModelID.VoiceRecordCount = 1, 'single VCED voice record counted');
    Reloaded.Model := ymTX81Z;
    S2.Position := 0;
    Check(Reloaded.Load_Voice_FromStream(S2, 0), 'reloads serialized voice and Yamaha extensions');
    Check(Reloaded.Model = ymTX81Z,
      'full SysEx load retains the caller-selected model profile');
    Check(Reloaded.HasEFEDS, 'YS EFEDS presence survives serialization and reload');
    Check(Reloaded.HasDELAY, 'DS-55 DELAY presence survives serialization and reload');
    P := Reloaded.Get_VCED_Params;
    Check((P.EFEDS.Preset = 7) and (P.EFEDS.Time = 44) and
      (P.EFEDS.Balance = 55), 'YS EFEDS parameter values survive SysEx round-trip');
    Check((P.DELAY.Delay_SW = 1) and (P.DELAY.Long_Short = 1),
      'DS-55 DELAY parameter values survive SysEx round-trip');
    CheckSysExRoundTrip(Reloaded, S2, S,
      'TX81Z voice with retained ACED, EFEDS and DELAY extensions');
    for I := 0 to High(Dumps) do
      if Dumps[I].Status <> ypsValid then
        raise Exception.CreateFmt('TX81Z frame %d format %.2x ID %s received %.2x expected %.2x: %s',
          [I, Dumps[I].FormatByte, Dumps[I].ExtensionID, Dumps[I].Checksum,
           Dumps[I].CalculatedChecksum, Dumps[I].Detail]);

    Voice.Model := ymDX11;
    Voice.SysExVoiceToStream(1, S2);
    ScanSysEx(S2, Frames);
    Check(Length(Frames) = 5, 'DX11 emits ACED2, ACED, YS EFEDS, DS-55 DELAY and VCED');
    ScanYamaha4OP(S2, Dumps, True);
    Check(Length(Dumps) = 5, 'DX11 extension structure count includes retained YS/DS-55 blocks');
    Check(Dumps[0].ExtensionID = 'LM  8023AE', 'DX11 ACED2 identifier is raw 10-byte ASCII');
    Check(Dumps[0].DeclaredDataLength = 20, 'DX11 ACED2 length includes identifier and 10 data bytes');
    Check(Dumps[1].ExtensionID = 'LM  8976AE', 'DX11 retains TX81Z ACED');
    Check(Dumps[2].ExtensionID = 'LM  8036EF', 'DX11 output retains YS EFEDS');
    Check(Dumps[3].ExtensionID = 'LM  8054DL', 'DX11 output retains DS-55 DELAY');
    Check(Dumps[4].Kind = ydkVCED, 'DX11 VCED follows all extension records');
    P := Voice.Get_VCED_Params;
    P.VCED.params[87] := 10;
    P.VCED.params[88] := 20;
    P.VCED.params[89] := 30;
    P.VCED.params[90] := 40;
    P.VCED.params[91] := 50;
    P.VCED.params[92] := 60;
    Check(Voice.Set_VCED_Params(P), 'set non-default DX11 PEG values');
    Voice.SysExVoiceToStream(1, S2);
    ScanYamaha4OP(S2, Dumps, True);
    IdentifyYamaha4OPModel(S2, Dumps, ModelID);
    Check(ModelID.HasPEGData, 'non-default PEG bytes are detected');
    Check(not ModelID.ModelIdentified,
      'ACED2 plus active PEG remains ambiguous between DX11 and V50');
    Reloaded.Model := ymDX11;
    S2.Position := 0;
    Check(Reloaded.Load_Voice_FromStream(S2, 0), 'reload DX11 voice with PEG and retained extensions');
    CheckSysExRoundTrip(Reloaded, S2, S,
      'DX11 voice with ACED2, PEG, EFEDS and DELAY extensions');
    for I := 0 to High(Dumps) do
      if Dumps[I].Status <> ypsValid then
        raise Exception.CreateFmt('DX11 frame %d format %.2x ID %s received %.2x expected %.2x: %s',
          [I, Dumps[I].FormatByte, Dumps[I].ExtensionID, Dumps[I].Checksum,
           Dumps[I].CalculatedChecksum, Dumps[I].Detail]);

    Voice.Model := ymV50;
    Voice.SysExVoiceToStream(1, S2);
    ScanSysEx(S2, Frames);
    Check(Length(Frames) = 6, 'V50 emits ACED3, ACED2, ACED, YS EFEDS, DS-55 DELAY and VCED');
    ScanYamaha4OP(S2, Dumps, True);
    Check(Length(Dumps) = 6, 'V50 extension structure count includes YS/DS-55 blocks');
    Check(Dumps[0].ExtensionID = 'LM  8073AE', 'V50 ACED3 identifier is first');
    Check(Dumps[1].ExtensionID = 'LM  8023AE', 'V50 ACED2 identifier is second');
    Check(Dumps[2].ExtensionID = 'LM  8976AE', 'V50 ACED identifier is third');
    Check(Dumps[3].ExtensionID = 'LM  8036EF', 'V50 output retains YS EFEDS');
    Check(Dumps[4].ExtensionID = 'LM  8054DL', 'V50 output retains DS-55 DELAY');
    Check(Dumps[5].Kind = ydkVCED, 'V50 VCED is transmitted last');
    IdentifyYamaha4OPModel(S2, Dumps, ModelID);
    Check(ModelID.ModelIdentified and (ModelID.BestModel = ymV50),
      'ACED3 identifies V50 even when earlier model extensions are also present');
    Reloaded.Model := ymV50;
    S2.Position := 0;
    Check(Reloaded.Load_Voice_FromStream(S2, 0), 'reload V50 voice with ACED3 and retained extensions');
    CheckSysExRoundTrip(Reloaded, S2, S,
      'V50 voice with ACED3, ACED2, ACED, EFEDS and DELAY extensions');
    for I := 0 to High(Dumps) do
      if Dumps[I].Status <> ypsValid then
        raise Exception.CreateFmt('V50 frame %d format %.2x ID %s received %.2x expected %.2x: %s',
          [I, Dumps[I].FormatByte, Dumps[I].ExtensionID, Dumps[I].Checksum,
           Dumps[I].CalculatedChecksum, Dumps[I].Detail]);

    // Return PEG to its initialized values: DS-55/YS blocks alone must not
    // cause the four-operator detector to claim one of the four models.
    P := Voice.Get_VCED_Params;
    P.VCED.params[87] := 99;
    P.VCED.params[88] := 99;
    P.VCED.params[89] := 99;
    P.VCED.params[90] := 50;
    P.VCED.params[91] := 50;
    P.VCED.params[92] := 50;
    Check(Voice.Set_VCED_Params(P), 'reset PEG values before ambiguity test');
    Voice.Model := ymDX21;
    Voice.SysExVoiceToStream(1, S2);
    ScanSysEx(S2, Frames);
    Check(Length(Frames) = 3, 'DX21 still retains source YS and DS-55 extensions');
    ScanYamaha4OP(S2, Dumps, True);
    Check((Length(Dumps) = 3) and (Dumps[0].ExtensionID = 'LM  8036EF') and
      (Dumps[1].ExtensionID = 'LM  8054DL') and (Dumps[2].Kind = ydkVCED),
      'DS-55 and YS blocks are not dropped when selected model is DX21');
    IdentifyYamaha4OPModel(S2, Dumps, ModelID);
    Check(not ModelID.ModelIdentified,
      'VCED with only DS-55/YS extension blocks is not misidentified as a 4-OP model');

    // A 32-slot bank reports INIT/non-INIT counts but is shared by several
    // Yamaha 4-OP models, so count alone must not force a model.
    SetLength(BankPayload, 4096);
    FillChar(BankPayload[0], Length(BankPayload), 0);
    for I := 0 to 31 do
    begin
      if I < 8 then VoiceName := 'INIT VOICE'
      else VoiceName := Format('PATCH%.4d ', [I]);
      for J := 1 to 10 do
        BankPayload[I * 128 + 56 + J] := Ord(VoiceName[J]);
    end;
    S2.Clear;
    S2.WriteByte($F0); S2.WriteByte($43); S2.WriteByte($00);
    S2.WriteByte($04); S2.WriteByte($20); S2.WriteByte($00);
    S2.WriteBuffer(BankPayload[0], Length(BankPayload));
    S2.WriteByte(YamahaChecksum(BankPayload)); S2.WriteByte($F7);
    ScanYamaha4OP(S2, Dumps, True);
    IdentifyYamaha4OPModel(S2, Dumps, ModelID);
    Check((ModelID.VoiceRecordCount = 32) and
      (ModelID.NonInitVoiceCount = 24) and (ModelID.InitVoiceCount = 8),
      '32-voice VMEM bank reports its INIT and non-INIT voice counts');
    Check(not ModelID.ModelIdentified,
      '32-slot voice count alone remains ambiguous across 4-OP models');

    // A complete 100-voice collection can resemble a V50-sized memory,
    // but assembled librarian exports make record count non-identifying.
    S2.Clear;
    SetLength(VoicePayload, 93);
    for I := 0 to 99 do
    begin
      FillChar(VoicePayload[0], Length(VoicePayload), 0);
      if I < 20 then VoiceName := 'INIT VOICE'
      else VoiceName := Format('PATCH%.4d ', [I]);
      for J := 1 to 10 do
        VoicePayload[76 + J] := Ord(VoiceName[J]);
      S2.WriteByte($F0); S2.WriteByte($43); S2.WriteByte($00);
      S2.WriteByte($03); S2.WriteByte($00); S2.WriteByte($5D);
      S2.WriteBuffer(VoicePayload[0], Length(VoicePayload));
      S2.WriteByte(YamahaChecksum(VoicePayload)); S2.WriteByte($F7);
    end;
    ScanYamaha4OP(S2, Dumps, True);
    IdentifyYamaha4OPModel(S2, Dumps, ModelID);
    Check((ModelID.VoiceRecordCount = 100) and
      (ModelID.NonInitVoiceCount = 80) and (ModelID.InitVoiceCount = 20),
      '100-voice collection reports INIT/non-INIT totals');
    Check(not ModelID.ModelIdentified,
      '100-voice collection size is reported but never identifies V50 on its own');
    // DX11 ACED2 bytes 4..9 are reserved. Preserve their packed source
    // bit positions when an unrelated VCED field is edited and re-serialized.
    S.Clear;
    for I := 0 to 127 do S.WriteByte(0);
    S.Position := 9;  S.WriteByte($40);
    S.Position := 19; S.WriteByte($40);
    S.Position := 29; S.WriteByte($40);
    S.Position := 39; S.WriteByte($40);
    S.Position := 73; S.WriteByte($40);
    S.Position := 75; S.WriteByte($40);
    S.Position := 77; S.WriteByte($40);
    S.Position := 79; S.WriteByte($40);
    S.Position := 0;
    Voice.InitVoice;
    Voice.Model := ymDX11;
    Check(Voice.Load_VMEM_FromStream(S, 0),
      'DX11 packed VMEM fixture loads under DX11 model semantics');
    P := Voice.Get_VCED_Params;
    Check((P.ACED2.params[4] = 0) and (P.ACED2.params[5] = 0) and
      (P.ACED2.params[6] = 0) and (P.ACED2.params[7] = 0) and
      (P.ACED2.params[8] = 0) and (P.ACED2.params[9] = 0),
      'DX11 exposes ACED2 bytes 4..9 as reserved, not V50 parameters');
    P.VCED.params[77] := Ord('X');
    Check(Voice.Set_VCED_Params(P), 'edit unrelated DX11 voice-name parameter');
    S2.Clear;
    Check(Voice.Save_VMEM_ToStream(S2), 'save edited DX11 packed VMEM');
    SetLength(B1, S2.Size);
    S2.Position := 0;
    S2.ReadBuffer(B1[0], Length(B1));
    Check(((B1[9] and $40) <> 0) and ((B1[19] and $40) <> 0) and
      ((B1[29] and $40) <> 0) and ((B1[39] and $40) <> 0) and
      ((B1[73] and $40) <> 0) and ((B1[75] and $40) <> 0) and
      ((B1[77] and $40) <> 0) and ((B1[79] and $40) <> 0),
      'DX11 unrelated VCED edit preserves all reserved packed bit-6 values');

    // V50 continues to decode the same packed fields as its documented
    // fixed-range-mode and level-scaling-sign extension.
    Reloaded.Model := ymV50;
    Reloaded.InitVoice;
    S.Position := 0;
    Check(Reloaded.Load_VMEM_FromStream(S, 0),
      'V50 packed VMEM fixture loads');
    P := Reloaded.Get_VCED_Params;
    Check((P.ACED2.OP4_Fix_Range_Mode = 1) and
      (P.ACED2.OP2_Fix_Range_Mode = 1) and
      (P.ACED2.OP3_Fix_Range_Mode = 1) and
      (P.ACED2.OP1_Fix_Range_Mode = 1) and (P.ACED2.LS_Sign = 15),
      'V50 retains its packed fixed-range-mode and level-sign interpretation');

    WriteLn('All Yamaha voice record and model serialization tests passed.');
  finally
    S2.Free;
    S.Free;
    ValidationReport.Free;
    Reloaded.Free;
    Voice.Free;
  end;
end.
