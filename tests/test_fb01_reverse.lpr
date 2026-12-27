program test_fb01_reverse;
{$mode ObjFPC}{$H+}
uses Classes, SysUtils, untFB01Data, untFB01Convert, unt4OPVoice;
var VMEM: TFB01VMEM; Voice: TFB01Voice; Report: TStringList;
  Extensions: T4OP_V50_VCED_Params; Op, I: Integer;
begin
  FillChar(VMEM, SizeOf(VMEM), 0);
  for Op := 0 to 3 do
  begin
    VMEM[Op * 10 + 0] := 31;
    VMEM[Op * 10 + 1] := 24;
    VMEM[Op * 10 + 2] := 12;
    VMEM[Op * 10 + 3] := 8;
    VMEM[Op * 10 + 4] := 10;
    VMEM[Op * 10 + 5] := 40;
    VMEM[Op * 10 + 6] := 8;
    VMEM[Op * 10 + 7] := 50;
    VMEM[Op * 10 + 8] := 4;
    VMEM[Op * 10 + 9] := 3;
  end;
  VMEM[40] := 45;
  VMEM[41] := 50;
  VMEM[43] := 30;
  VMEM[44] := 40;
  VMEM[45] := $23;
  VMEM[46] := 24;
  VMEM[47] := 5;
  VMEM[48] := 4;
  VMEM[49] := 30;
  // Bytes 79 and 80 are AMEM3/effect data in a 128-byte VMEM record;
  // fixed/fine-frequency fields belong to ACED SysEx extensions, not VMEM.
  VMEM[79] := 1;
  VMEM[80] := 2;
  for I := 0 to 9 do
    if I < 9 then VMEM[57 + I] := Ord('T') + (I mod 10)
    else VMEM[57 + I] := 32;
  Report := TStringList.Create;
  try
    if not FourOPVMEMToFB01(VMEM, ftmTX81Z, Voice, Report) then
      raise Exception.Create('Yamaha 4OP to FB-01 conversion failed: ' + Report.Text);
    if FB01VoiceName(Voice) <> 'TUVWXYZ' then
      raise Exception.Create('Voice name conversion failed: ' + FB01VoiceName(Voice));
    if (Voice.Data[12] and 7) <> 5 then
      raise Exception.Create('Algorithm mapping failed');
    if ((Voice.Data[12] shr 3) and 7) <> 5 then
      raise Exception.Create('Feedback mapping failed');
    if Voice.Data[11] <> $78 then
      raise Exception.Create('Operator enable flags were not initialized');
    if Pos('Converted 128-byte', Report.Text) = 0 then
      raise Exception.Create('Conversion report missing');
    if Pos('Fixed/fine frequency', Report.Text) > 0 then
      raise Exception.Create('VMEM AMEM3 bytes were incorrectly interpreted as ACED fixed/fine-frequency data');
    // ACED is separate from the 128-byte VMEM record. When supplied from a
    // decoded SysEx voice, the extension-aware API must report its quantization.
    FillChar(Extensions, SizeOf(Extensions), 0);
    Extensions.ACED.params[15] := 1; // OP1 fixed-frequency extension
    Extensions.ACED.params[17] := 2; // OP1 fine-ratio extension
    if not FourOPVMEMToFB01Ex(VMEM, ftmTX81Z, Extensions, True, False,
      Voice, Report) then
      raise Exception.Create('Extension-aware Yamaha 4OP to FB-01 conversion failed');
    if Pos('Loss warning: fixed-frequency', Report.Text) = 0 then
      raise Exception.Create('ACED fixed/fine frequency loss was not reported');
    if Pos('OP1 fixed/fine extension', Report.Text) = 0 then
      raise Exception.Create('ACED fixed/fine loss was not attributed to OP1');
  finally Report.Free end;
  WriteLn('Yamaha 4OP to FB-01 conversion tests passed');
end.
