program test_voice_data;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, unt4OPVoice, untYamaha4OPProfiles, untSafeFileUtils, untSysExScanner,
  untYamaha4OPSysEx;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then raise Exception.Create('FAIL: ' + AMessage);
end;

var
  Voice, Reloaded: T4OPVoiceContainer;
  S, S2: TMemoryStream;
  Hash: string;
  B1, B2: array of Byte;
  Frames: TSysExFrames;
  Dumps: TYamaha4OPDumps;
  I: Integer;
begin
  Check(SizeOf(T4OP_VCED_Params) = 94, 'VCED in-memory record layout');
  Check(SizeOf(T4OP_ACED_Params) = 23, 'ACED record layout');
  Check(SizeOf(T4OP_ACED2_Params) = 10, 'ACED2 record layout');
  Check(SizeOf(T4OP_ACED3_Params) = 20, 'ACED3 record layout');
  Check(SizeOf(T4OP_VMEM_Params) = 73, 'VMEM record layout');
  Check(SizeOf(T4OP_AVMEM_Params) = 11, 'AMEM record layout');
  Check(SizeOf(T4OP_AVMEM3_Params) = 44, 'AMEM3 record layout');
  Voice := T4OPVoiceContainer.Create;
  Reloaded := T4OPVoiceContainer.Create;
  S := TMemoryStream.Create;
  S2 := TMemoryStream.Create;
  try
    Voice.InitVoice;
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
    Check(Length(Frames) = 2, 'TX81Z emits VCED and ACED only');
    ScanYamaha4OP(S2, Dumps, True);
    Check(Length(Dumps) = 2, 'TX81Z extension structure count');
    Check(Dumps[0].ExtensionID = 'LM  8976AE', 'TX81Z ACED identifier is raw 10-byte ASCII');
    Check(Dumps[0].DeclaredDataLength = 33, 'TX81Z ACED length includes identifier and 23 data bytes');
    Check(Dumps[1].Kind = ydkVCED, 'TX81Z VCED follows ACED');
    for I := 0 to High(Dumps) do
      if Dumps[I].Status <> ypsValid then
        raise Exception.CreateFmt('TX81Z frame %d format %.2x ID %s received %.2x expected %.2x: %s',
          [I, Dumps[I].FormatByte, Dumps[I].ExtensionID, Dumps[I].Checksum,
           Dumps[I].CalculatedChecksum, Dumps[I].Detail]);

    Voice.Model := ymDX11;
    Voice.SysExVoiceToStream(1, S2);
    ScanSysEx(S2, Frames);
    Check(Length(Frames) = 3, 'DX11 emits ACED2, ACED and VCED');
    ScanYamaha4OP(S2, Dumps, True);
    Check(Length(Dumps) = 3, 'DX11 extension structure count');
    Check(Dumps[0].ExtensionID = 'LM  8023AE', 'DX11 ACED2 identifier is raw 10-byte ASCII');
    Check(Dumps[0].DeclaredDataLength = 20, 'DX11 ACED2 length includes identifier and 10 data bytes');
    Check(Dumps[1].ExtensionID = 'LM  8976AE', 'DX11 retains TX81Z ACED');
    Check(Dumps[2].Kind = ydkVCED, 'DX11 VCED follows ACED2 and ACED');
    for I := 0 to High(Dumps) do
      if Dumps[I].Status <> ypsValid then
        raise Exception.CreateFmt('DX11 frame %d format %.2x ID %s received %.2x expected %.2x: %s',
          [I, Dumps[I].FormatByte, Dumps[I].ExtensionID, Dumps[I].Checksum,
           Dumps[I].CalculatedChecksum, Dumps[I].Detail]);

    Voice.Model := ymV50;
    Voice.SysExVoiceToStream(1, S2);
    ScanSysEx(S2, Frames);
    Check(Length(Frames) = 4, 'V50 emits VCED, ACED, ACED2 and ACED3');
    ScanYamaha4OP(S2, Dumps, True);
    Check(Length(Dumps) = 4, 'V50 extension structure count');
    Check(Dumps[0].ExtensionID = 'LM  8073AE', 'V50 ACED3 identifier is first');
    Check(Dumps[1].ExtensionID = 'LM  8023AE', 'V50 ACED2 identifier is second');
    Check(Dumps[2].ExtensionID = 'LM  8976AE', 'V50 ACED identifier is third');
    Check(Dumps[3].Kind = ydkVCED, 'V50 VCED is transmitted last');
    for I := 0 to High(Dumps) do
      if Dumps[I].Status <> ypsValid then
        raise Exception.CreateFmt('V50 frame %d format %.2x ID %s received %.2x expected %.2x: %s',
          [I, Dumps[I].FormatByte, Dumps[I].ExtensionID, Dumps[I].Checksum,
           Dumps[I].CalculatedChecksum, Dumps[I].Detail]);

    Voice.Model := ymDX21;
    Voice.SysExVoiceToStream(1, S2);
    ScanSysEx(S2, Frames);
    Check(Length(Frames) = 1, 'DX21 emits only VCED');
    WriteLn('All Yamaha voice record and model serialization tests passed.');
  finally
    S2.Free;
    S.Free;
    Reloaded.Free;
    Voice.Free;
  end;
end.
