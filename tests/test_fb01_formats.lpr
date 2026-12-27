program test_fb01_formats;
{$mode ObjFPC}{$H+}
uses Classes, SysUtils, untFB01Data, untFB01Convert;
var TFI: array[0..41] of Byte; ShortTFI: array[0..40] of Byte;
  VGI: array[0..42] of Byte; Voice: TFB01Voice; Err: string; Op, Base: Integer;
begin
  FillChar(TFI, SizeOf(TFI), 0);
  TFI[0] := 3; TFI[1] := 5;
  for Op := 0 to 3 do
  begin
    Base := 10 * Op + 2;
    TFI[Base] := 2;       // MUL
    TFI[Base + 1] := 3;   // DT
    TFI[Base + 2] := 70 + Op;
    TFI[Base + 3] := 1;   // RS
    TFI[Base + 4] := 31;  // AR
    TFI[Base + 5] := 20;  // DR
    TFI[Base + 6] := 15;  // SR
    TFI[Base + 7] := 5;   // RR
    TFI[Base + 8] := 8;   // SL
  end;
  if not FB01FromTFI(TFI, 'TestVoice.tfi', Voice, Err) then
    raise Exception.Create(Err);
  if FB01VoiceName(Voice) <> 'TestVoi' then
    raise Exception.Create('TFI filename-to-voice-name mapping failed');
  if Voice.Data[12] <> 43 then raise Exception.Create('TFI algorithm/feedback mapping failed');
  if Voice.Data[16] <> 70 then raise Exception.Create('TFI OP1 output level mapping failed');
  if Voice.Data[19] <> $32 then raise Exception.Create('TFI detune/multiplier mapping failed');
  if Voice.Data[20] <> $5F then raise Exception.Create('TFI rate-scaling/attack mapping failed');
  if Voice.Data[23] <> $85 then raise Exception.Create('TFI sustain-level/release mapping failed');

  FillChar(VGI, SizeOf(VGI), 0);
  VGI[0] := TFI[0]; VGI[1] := TFI[1]; VGI[2] := $23;
  Move(TFI[2], VGI[3], 40);
  if not FB01FromVGI(VGI, 'VGIvoice.vgi', Voice, Err) then
    raise Exception.Create(Err);
  if Voice.Data[13] <> $23 then raise Exception.Create('VGI AMS/PMS byte mapping failed');
  Move(TFI[0], ShortTFI[0], SizeOf(ShortTFI));
  if FB01FromTFI(ShortTFI, 'broken.tfi', Voice, Err) then
    raise Exception.Create('Truncated TFI data was unexpectedly accepted');
  if Pos('exactly 42 bytes', Err) = 0 then
    raise Exception.Create('TFI length diagnostic missing');
  WriteLn('TFI/VGI format tests passed');
end.
