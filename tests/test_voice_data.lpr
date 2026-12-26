program test_voice_data;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, unt4OPVoice, untSafeFileUtils;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then raise Exception.Create('FAIL: ' + AMessage);
end;

var
  Voice, Reloaded: T4OPVoiceContainer;
  S, S2: TMemoryStream;
  Hash: string;
  B1, B2: array of Byte;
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
    WriteLn('All Yamaha voice record tests passed.');
  finally
    S2.Free;
    S.Free;
    Reloaded.Free;
    Voice.Free;
  end;
end.
