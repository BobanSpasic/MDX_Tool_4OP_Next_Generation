program test_yamaha_validation;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untParConst, untYamaha4OPProfiles,
  untYamaha4OPValidation, untYamaha4OPSysEx, unt4OPVoice;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then raise Exception.Create('FAIL: ' + AMessage);
end;

var
  VCED, ACED, ACED2, ACED3: array of Byte;
  Report: TStringList;
  P: TYamaha4OPExtensionPolicy;
  S: TMemoryStream;
  Voice: T4OPVoiceContainer;
  Params: T4OP_V50_VCED_Params;
  ParsedModel: TYamaha4OPModel;
  RangeMin, RangeMax: Byte;
  MinValues, MaxValues, TestBlock: array of Byte;
  I: Integer;
begin
  Report := TStringList.Create;
  S := TMemoryStream.Create;
  Voice := T4OPVoiceContainer.Create;
  try
    Check(TryParseModelName('dx11', ParsedModel), 'DX11 model name parses');
    Check(ParsedModel = ymDX11, 'DX11 name maps to internal DX11 model');
    Check(TryParseModelName('V2', ParsedModel), 'regional V2 alias parses case-insensitively');
    Check(ParsedModel = ymDX11, 'V2 alias maps to the same internal DX11 model');
    Check(TryParseModelName('Yamaha V2', ParsedModel), 'qualified Yamaha V2 alias parses');
    Check(ParsedModel = ymDX11, 'qualified V2 alias maps to DX11');
    Check(TryParseModelName('dx11/v2', ParsedModel), 'combined DX11/V2 alias parses');
    Check(ParsedModel = ymDX11, 'combined alias maps to DX11');
    Check(not TryParseModelName('V2X', ParsedModel), 'unknown near-match is not accepted');

    // Guard the model-profile API itself, independently of voice normalization.
    Check(GetVCEDParameterRange(ymDX21, 3, RangeMin, RangeMax) and
      (RangeMin = 0) and (RangeMax = 15), 'DX21 release-rate range includes zero');
    Check(GetVCEDParameterRange(ymTX81Z, 3, RangeMin, RangeMax) and
      (RangeMin = 1) and (RangeMax = 15), 'TX81Z release-rate range excludes zero');
    Check(GetVCEDParameterRange(ymDX11, 75, RangeMin, RangeMax) and
      (RangeMin = 0) and (RangeMax = 100), 'DX11 BC pitch-bias range reaches 100');
    Check(not GetVCEDParameterRange(ymTX81Z, 87, RangeMin, RangeMax),
      'TX81Z PEG parameters are not applicable');
    Check(GetVCEDParameterRange(ymDX11, 87, RangeMin, RangeMax),
      'DX11 PEG parameters are active');
    Check(not GetVCEDParameterRange(ymDX11, 93, RangeMin, RangeMax),
      'parameter-change-only operator switch is outside bulk VCED');
    Check(not GetVCEDParameterRange(ymDX11, -1, RangeMin, RangeMax) and
      not GetVCEDParameterRange(ymDX11, 94, RangeMin, RangeMax),
      'VCED range API rejects indexes outside the bulk payload');
    Check(GetACEDParameterRange(ymTX81Z, 1, RangeMin, RangeMax) and
      (RangeMin = 0) and (RangeMax = 7),
      'TX81Z fixed-frequency range retains documented ambiguity without clamping zero');
    Check(not GetACEDParameterRange(ymV50, 0, RangeMin, RangeMax),
      'V50 ACED uses its dedicated parameter table');
    Check(GetACED2ParameterRange(ymDX11, 3, RangeMin, RangeMax) and
      (RangeMin = 0) and (RangeMax = 99),
      'DX11 ACED2 semantic range is exposed');
    Check(not GetACED2ParameterRange(ymDX11, 4, RangeMin, RangeMax),
      'DX11 ACED2 reserved fields have no invented semantic range');

    SetLength(VCED, 93);
    SetLength(ACED, 23);
    SetLength(ACED2, 10);
    SetLength(ACED3, 20);
    Check(GetDefinedValues(V50VCED, fInit, VCED), 'V50 VCED defaults available');
    Check(GetDefinedValues(V50ACED, fInit, ACED), 'V50 ACED defaults available');
    Check(GetDefinedValues(V50ACED2, fInit, ACED2), 'V50 ACED2 defaults available');
    Check(GetDefinedValues(V50ACED3, fInit, ACED3), 'V50 ACED3 defaults available');
    Check(ValidateV50VoiceBlocks(VCED, ACED, ACED2, ACED3, True, True, True, Report),
      'factory-default V50 voice validates');
    Check(Report.Count = 0, 'valid defaults produce no warnings');

    // Exercise every semantic V50 field against its table boundaries. Reserved
    // extension bytes are deliberately excluded from these range tests.
    SetLength(MinValues, 93);
    SetLength(MaxValues, 93);
    Check(GetDefinedValues(V50VCED, fMin, MinValues) and
      GetDefinedValues(V50VCED, fMax, MaxValues), 'V50 VCED range tables available');
    for I := 0 to 92 do
    begin
      if MaxValues[I] < 255 then
      begin
        TestBlock := Copy(VCED, 0, Length(VCED));
        TestBlock[I] := MaxValues[I] + 1;
        Report.Clear;
        Check(not ValidateV50VoiceBlocks(TestBlock, ACED, ACED2, ACED3,
          True, True, True, Report), 'V50 VCED upper boundary enforced at index ' + IntToStr(I));
      end;
      if MinValues[I] > 0 then
      begin
        TestBlock := Copy(VCED, 0, Length(VCED));
        TestBlock[I] := MinValues[I] - 1;
        Report.Clear;
        Check(not ValidateV50VoiceBlocks(TestBlock, ACED, ACED2, ACED3,
          True, True, True, Report), 'V50 VCED lower boundary enforced at index ' + IntToStr(I));
      end;
    end;

    SetLength(MinValues, 23);
    SetLength(MaxValues, 23);
    Check(GetDefinedValues(V50ACED, fMin, MinValues) and
      GetDefinedValues(V50ACED, fMax, MaxValues), 'V50 ACED range tables available');
    for I := 0 to 22 do
    begin
      if MaxValues[I] < 255 then
      begin
        TestBlock := Copy(ACED, 0, Length(ACED));
        TestBlock[I] := MaxValues[I] + 1;
        Report.Clear;
        Check(not ValidateV50VoiceBlocks(VCED, TestBlock, ACED2, ACED3,
          True, True, True, Report), 'V50 ACED upper boundary enforced at index ' + IntToStr(I));
      end;
      if MinValues[I] > 0 then
      begin
        TestBlock := Copy(ACED, 0, Length(ACED));
        TestBlock[I] := MinValues[I] - 1;
        Report.Clear;
        Check(not ValidateV50VoiceBlocks(VCED, TestBlock, ACED2, ACED3,
          True, True, True, Report), 'V50 ACED lower boundary enforced at index ' + IntToStr(I));
      end;
    end;

    SetLength(MinValues, 10);
    SetLength(MaxValues, 10);
    Check(GetDefinedValues(V50ACED2, fMin, MinValues) and
      GetDefinedValues(V50ACED2, fMax, MaxValues), 'V50 ACED2 range tables available');
    for I := 0 to 8 do
    begin
      if MaxValues[I] < 255 then
      begin
        TestBlock := Copy(ACED2, 0, Length(ACED2));
        TestBlock[I] := MaxValues[I] + 1;
        Report.Clear;
        Check(not ValidateV50VoiceBlocks(VCED, ACED, TestBlock, ACED3,
          True, True, True, Report), 'V50 ACED2 upper boundary enforced at index ' + IntToStr(I));
      end;
      if MinValues[I] > 0 then
      begin
        TestBlock := Copy(ACED2, 0, Length(ACED2));
        TestBlock[I] := MinValues[I] - 1;
        Report.Clear;
        Check(not ValidateV50VoiceBlocks(VCED, ACED, TestBlock, ACED3,
          True, True, True, Report), 'V50 ACED2 lower boundary enforced at index ' + IntToStr(I));
      end;
    end;

    SetLength(MinValues, 20);
    SetLength(MaxValues, 20);
    Check(GetDefinedValues(V50ACED3, fMin, MinValues) and
      GetDefinedValues(V50ACED3, fMax, MaxValues), 'V50 ACED3 range tables available');
    for I := 0 to 7 do
    begin
      if MaxValues[I] < 255 then
      begin
        TestBlock := Copy(ACED3, 0, Length(ACED3));
        TestBlock[I] := MaxValues[I] + 1;
        Report.Clear;
        Check(not ValidateV50VoiceBlocks(VCED, ACED, ACED2, TestBlock,
          True, True, True, Report), 'V50 ACED3 upper boundary enforced at index ' + IntToStr(I));
      end;
      if MinValues[I] > 0 then
      begin
        TestBlock := Copy(ACED3, 0, Length(ACED3));
        TestBlock[I] := MinValues[I] - 1;
        Report.Clear;
        Check(not ValidateV50VoiceBlocks(VCED, ACED, ACED2, TestBlock,
          True, True, True, Report), 'V50 ACED3 lower boundary enforced at index ' + IntToStr(I));
      end;
    end;

    // Reserved extension bytes are opaque: do not range-check or rewrite them.
    ACED2[9] := 255;
    ACED3[8] := 254;
    ACED3[19] := 253;
    Report.Clear;
    Check(ValidateV50VoiceBlocks(VCED, ACED, ACED2, ACED3, True, True, True, Report),
      'reserved V50 ACED2/ACED3 bytes are not semantically range-checked');
    Check(Report.Count = 0, 'reserved V50 bytes produce no semantic warnings');
    ACED2[9] := 0;
    ACED3[8] := 0;
    ACED3[19] := 0;

    S.WriteByte($F0); S.WriteByte($43); S.WriteByte($00);
    S.WriteByte($03); S.WriteByte($00); S.WriteByte($5D);
    S.WriteBuffer(VCED[0], Length(VCED));
    S.WriteByte(YamahaChecksum(VCED));
    S.WriteByte($F7);
    S.Position := 0;
    Check(ValidateV50VCEDStream(S, 0, Report),
      'V50 VCED can be validated directly from a SysEx stream');

    VCED[0] := 255;
    Report.Clear;
    Check(not ValidateV50VoiceBlocks(VCED, ACED, ACED2, ACED3, True, True, True, Report),
      'out-of-range VCED parameter is detected');

    P := GetExtensionPolicy(ymTX81Z);
    Check(P.HasACED and not P.HasACED2 and not P.HasACED3,
      'TX81Z extension profile');
    Check(not P.HasDelay and not P.HasEFEDS,
      'TX81Z does not inherit unrelated DELAY/EFEDS data');

    P := GetExtensionPolicy(ymDX11);
    Check(P.HasACED and P.HasACED2 and not P.HasACED3,
      'DX11 inherits TX81Z ACED and adds ACED2, but not V50 ACED3');
    Check(not P.HasDelay and not P.HasEFEDS,
      'DX11 does not inherit unrelated DELAY/EFEDS data');

    P := GetExtensionPolicy(ymV50);
    Check(P.HasACED and P.HasACED2 and P.HasACED3,
      'V50 extension profile');

    Voice.InitVoice;
    Voice.Model := ymV50;
    Params := Voice.Get_VCED_Params;
    Params.VCED.params[0] := 255;
    Params.VCED.params[93] := 250; // operator on/off is not in the 93-byte VCED dump
    Params.ACED.params[0] := 255;
    Params.ACED2.params[9] := 255;
    Params.ACED3.params[8] := 254;
    Params.ACED3.params[19] := 253;
    Params.DELAY.params[0] := 99;
    Params.EFEDS.params[0] := 99;
    Check(Voice.Set_VCED_Params(Params), 'inject out-of-range V50 values');
    Report.Clear;
    Check(NormalizeV50Voice(Voice, Report), 'V50 normalization succeeds');
    Params := Voice.Get_VCED_Params;
    Check(Params.VCED.params[0] < 255, 'V50 VCED value is clamped');
    Check(Params.ACED.params[0] < 255, 'V50 ACED value is clamped');
    Check(Params.ACED2.params[9] = 255, 'reserved ACED2 byte is preserved');
    Check(Params.ACED3.params[8] = 254, 'reserved ACED3 byte 8 is preserved');
    Check(Params.ACED3.params[19] = 253, 'reserved ACED3 final byte is preserved');
    Check(Params.VCED.params[93] = 250, 'non-transmitted operator switch is not clamped');
    Check(Params.DELAY.params[0] = 99, 'DELAY is left untouched');
    Check(Params.EFEDS.params[0] = 99, 'EFEDS is left untouched');
    Voice.Model := ymDX11;
    Report.Clear;
    Check(not NormalizeV50Voice(Voice, Report), 'V50 normalization refuses DX11 model');

    Voice.InitVoice;
    Voice.Model := ymV50;
    Voice.HasACED := True; Voice.HasACED2 := True; Voice.HasACED3 := True;
    Params := Voice.Get_VCED_Params;
    Params.VCED.params[0] := 255;
    Params.VCED.params[93] := 240;
    Params.DELAY.params[0] := 88;
    Params.EFEDS.params[0] := 77;
    Check(Voice.Set_VCED_Params(Params), 'prepare legacy normalizer test');
    Voice.Normalize;
    Params := Voice.Get_VCED_Params;
    Check(Params.VCED.params[0] < 255, 'legacy Normalize clamps V50 VCED');
    Check(Params.VCED.params[93] = 240, 'legacy Normalize preserves operator switch byte');
    Check(Params.DELAY.params[0] = 88, 'legacy Normalize does not alter DELAY');
    Check(Params.EFEDS.params[0] = 77, 'legacy Normalize does not alter EFEDS');
    Report.Clear;
    Voice.Model := ymDX11;
    Check(Voice.CheckMinMax(Report), 'model-aware range checker accepts documented DX11-compatible voice');
    WriteLn('All Yamaha validation/profile tests passed.');
  finally
    Voice.Free;
    S.Free;
    Report.Free;
  end;
end.
