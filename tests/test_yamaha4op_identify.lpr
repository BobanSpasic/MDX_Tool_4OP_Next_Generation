program test_yamaha4op_identify;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untYamaha4OPSysEx, untYamaha4OPIdentify,
  untYamaha4OPProfiles;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then
    raise Exception.Create('FAIL: ' + AMessage);
end;

procedure BuildExtension(S: TMemoryStream; const AID: RawByteString);
var
  Data: array[0..10] of Byte;
  I: Integer;
begin
  if Length(AID) <> 10 then
    raise Exception.Create('Extension ID must contain exactly 10 bytes');
  for I := 0 to 9 do Data[I] := Ord(AID[I + 1]);
  Data[10] := $35;
  S.Clear;
  S.WriteByte($F0);
  S.WriteByte($43);
  S.WriteByte($00);
  S.WriteByte($7E);
  S.WriteByte(0);
  S.WriteByte(11);
  S.WriteBuffer(Data[0], SizeOf(Data));
  S.WriteByte(YamahaChecksum(Data));
  S.WriteByte($F7);
  S.Position := 0;
end;

procedure BuildVCEDWithPEG(S: TMemoryStream);
var
  Data: array[0..92] of Byte;
  I: Integer;
begin
  FillChar(Data, SizeOf(Data), 0);
  for I := 0 to 9 do Data[77 + I] := Ord(' ');
  Data[77] := Ord('I'); Data[78] := Ord('N'); Data[79] := Ord('I');
  Data[80] := Ord('T'); Data[81] := Ord(' '); Data[82] := Ord('V');
  Data[83] := Ord('O'); Data[84] := Ord('I'); Data[85] := Ord('C');
  Data[86] := Ord('E');
  Data[87] := 90; Data[88] := 90; Data[89] := 90;
  Data[90] := 40; Data[91] := 40; Data[92] := 40;
  S.Clear;
  S.WriteByte($F0);
  S.WriteByte($43);
  S.WriteByte($00);
  S.WriteByte($03);
  S.WriteByte(0);
  S.WriteByte(93);
  S.WriteBuffer(Data[0], SizeOf(Data));
  S.WriteByte(YamahaChecksum(Data));
  S.WriteByte($F7);
  S.Position := 0;
end;

procedure AppendVCED(S: TMemoryStream; const AName: string);
var
  Data: array[0..92] of Byte;
  I: Integer;
begin
  if Length(AName) <> 10 then
    raise Exception.Create('Voice name must contain exactly 10 characters');
  FillChar(Data, SizeOf(Data), 0);
  for I := 1 to 10 do Data[76 + I] := Ord(AName[I]);
  S.Position := S.Size;
  S.WriteByte($F0);
  S.WriteByte($43);
  S.WriteByte($00);
  S.WriteByte($03);
  S.WriteByte(0);
  S.WriteByte(93);
  S.WriteBuffer(Data[0], SizeOf(Data));
  S.WriteByte(YamahaChecksum(Data));
  S.WriteByte($F7);
  S.Position := 0;
end;

procedure Identify(S: TMemoryStream;
  out R: TYamaha4OPModelIdentification);
var
  Dumps: TYamaha4OPDumps;
begin
  ScanYamaha4OP(S, Dumps, True);
  IdentifyYamaha4OPModel(S, Dumps, R);
end;

var
  S: TMemoryStream;
  R: TYamaha4OPModelIdentification;
  I: Integer;
begin
  S := TMemoryStream.Create;
  try
    BuildExtension(S, 'LM  8976AE');
    Identify(S, R);
    Check(R.HasACED, 'ACED extension detected');
    Check(not R.ModelIdentified,
      'shared ACED extension alone must not identify a unique model');

    BuildExtension(S, 'LM  8023AE');
    Identify(S, R);
    Check(R.HasACED2, 'ACED2 extension detected');
    Check(not R.ModelIdentified,
      'shared ACED2 extension alone must not distinguish DX11 and V50');

    BuildExtension(S, 'LM  8073AE');
    Identify(S, R);
    Check(R.HasACED3 and R.ModelIdentified and (R.BestModel = ymV50),
      'ACED3 identifies the V50 profile');

    BuildExtension(S, 'LM  8976PE');
    Identify(S, R);
    Check(R.HasDX11PCED and R.ModelIdentified and (R.BestModel = ymDX11),
      'DX11 PCED identifies the DX11/V2 profile');

    BuildExtension(S, 'LM  8976PM');
    Identify(S, R);
    Check(R.HasDX11PMEM and R.ModelIdentified and (R.BestModel = ymDX11),
      'DX11 PMEM identifies the DX11/V2 profile');

    BuildExtension(S, 'LM  8073PE');
    Identify(S, R);
    Check(R.HasV50PCED and R.ModelIdentified and (R.BestModel = ymV50),
      'V50 PCED identifies the V50 profile');

    BuildExtension(S, 'LM  8073PM');
    Identify(S, R);
    Check(R.HasV50PMEM and R.ModelIdentified and (R.BestModel = ymV50),
      'V50 PMEM identifies the V50 profile');

    BuildExtension(S, 'LM  8054DL');
    Identify(S, R);
    Check(R.HasDS55Delay and not R.ModelIdentified,
      'DS55 DELAY is detected but does not identify a 4-OP model');

    BuildExtension(S, 'LM  8036EF');
    Identify(S, R);
    Check(R.HasYSEFEDS and not R.ModelIdentified,
      'YS EFEDS is detected but does not identify a 4-OP model');

    BuildVCEDWithPEG(S);
    Identify(S, R);
    Check(R.HasPEGData, 'populated PEG bytes are detected');
    Check(not R.ModelIdentified,
      'PEG data alone must not distinguish DX11 from V50');

    // A large collection may weakly favor V50-sized libraries, but must not
    // become a model assertion without model-specific extension evidence.
    S.Clear;
    for I := 1 to 100 do AppendVCED(S, 'VOICE ' + Format('%4.4d', [I]));
    Identify(S, R);
    Check((R.VoiceRecordCount = 100) and (R.NonInitVoiceCount = 100),
      '100 separate voice records are counted');
    Check((R.Scores[ymV50] = 15) and not R.ModelIdentified,
      '100 non-INIT voices weakly favor V50 without forcing identification');

    WriteLn('All Yamaha 4OP model-identification tests passed.');
  finally
    S.Free;
  end;
end.
