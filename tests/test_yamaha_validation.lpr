program test_yamaha_validation;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untParConst, untYamaha4OPProfiles,
  untYamaha4OPValidation, untYamaha4OPSysEx;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then raise Exception.Create('FAIL: ' + AMessage);
end;

var
  VCED, ACED, ACED2, ACED3: array of Byte;
  Report: TStringList;
  P: TYamaha4OPExtensionPolicy;
  S: TMemoryStream;
begin
  Report := TStringList.Create;
  S := TMemoryStream.Create;
  try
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
    Check(P.HasACED2 and not P.HasACED3,
      'DX11 extension profile excludes V50 ACED3');
    Check(not P.HasDelay and not P.HasEFEDS,
      'DX11 does not inherit unrelated DELAY/EFEDS data');

    P := GetExtensionPolicy(ymV50);
    Check(P.HasACED and P.HasACED2 and P.HasACED3,
      'V50 extension profile');
    WriteLn('All Yamaha validation/profile tests passed.');
  finally
    S.Free;
    Report.Free;
  end;
end.
