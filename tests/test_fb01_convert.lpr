program test_fb01_convert;
{$mode ObjFPC}{$H+}
uses Classes, SysUtils, untFB01Data, untFB01Convert;
var Voice: TFB01Voice; VMEM: TFB01VMEM; Report: TStringList; I: Integer;
begin
  FillChar(Voice, SizeOf(Voice), 0);
  for I := 0 to 6 do Voice.Data[I] := Ord('A') + I;
  Voice.Data[8] := 100;
  Voice.Data[9] := $80 + 70;
  Voice.Data[10] := $40 + 80;
  Voice.Data[11] := $78;
  Voice.Data[12] := $2D; // feedback 5, algorithm 5
  Voice.Data[13] := $23; // PMS 2, AMS 3
  Voice.Data[14] := $60; // sample-and-hold LFO
  Voice.Data[15] := 244; // signed -12 semitones
  Voice.Data[$3A] := $C0; // mono + portamento 64
  Voice.Data[$3B] := $25; // modulation wheel + pitch bend 5
  // FB-01 OP4 is mapped to the first 4OP internal operator slot (offset 30).
  Voice.Data[28] := 18; // FB-01 OP2 attack rate
  Voice.Data[36] := 22; // FB-01 OP3 attack rate
  Voice.Data[40] := 50;
  Voice.Data[41] := $D0; // negative level scaling, KVS 5
  Voice.Data[42] := $A3; // LS depth 10, TL adjust 3
  Voice.Data[43] := $21; // detune 2, multiplier 1
  Voice.Data[44] := $5F; // rate scaling 1, AR 31
  Voice.Data[45] := $A7; // AME on, D1R 7
  Voice.Data[46] := $80 + 9; // IH 2, D2R 9
  Voice.Data[47] := $B4; // D1L 4, RR 4

  Report := TStringList.Create;
  try
    if not FB01To4OPVMEM(Voice, ftmTX81Z, VMEM, Report) then
      raise Exception.Create('FB-01 to 4OP conversion returned false');
    if VMEM[40] <> 45 then raise Exception.Create('Algorithm/feedback mapping failed');
    if VMEM[30] <> 31 then raise Exception.Create('FB-01 OP4 -> VMM OP1 attack-rate mapping failed');
    if VMEM[10] <> 22 then raise Exception.Create('FB-01 OP3 -> VMM OP2 attack-rate mapping failed');
    if VMEM[20] <> 18 then raise Exception.Create('FB-01 OP2 -> VMM OP3 attack-rate mapping failed');
    if VMEM[31] <> 7 then raise Exception.Create('OP4 decay-rate mapping failed');
    if VMEM[33] <> 4 then raise Exception.Create('OP4 release/level mapping failed');
    if VMEM[39] shr 6 <> 0 then raise Exception.Create('TX81Z negative level-scaling must be disabled');
    if VMEM[38] <> 6 then raise Exception.Create('FB-01 multiplier/frequency mapping failed');
    if VMEM[46] <> 12 then raise Exception.Create('Transpose normalization failed');
    if VMEM[47] <> 5 then raise Exception.Create('Pitch-bend range mapping failed');
    if VMEM[48] <> 12 then raise Exception.Create('Mono/sustain flag mapping failed');
    if VMEM[49] <> 49 then raise Exception.Create('Portamento time mapping failed');
    if VMEM[51] = 0 then raise Exception.Create('Modulation wheel pitch-depth routing failed');
    for I := 0 to 6 do
      if VMEM[57 + I] <> Voice.Data[I] then raise Exception.Create('Voice name mapping failed');
    if not FB01To4OPVMEM(Voice, ftmV50, VMEM, Report) then
      raise Exception.Create('FB-01 to V50 conversion returned false');
    if (VMEM[39] and $40) = 0 then
      raise Exception.Create('V50 negative level-scaling extension was not retained');
  finally Report.Free end;
  WriteLn('FB-01 to Yamaha 4OP conversion tests passed');
end.
