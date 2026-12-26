program test_scanner;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untSysExScanner, untBinaryUtils;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then raise Exception.Create('FAIL: ' + AMessage);
end;

var
  S: TMemoryStream;
  Frames: TSysExFrames;
  B: array[0..8] of Byte = ($01, $F0, $43, $00, $01, $7F, $F7, $02, $03);
begin
  S := TMemoryStream.Create;
  try
    S.WriteBuffer(B, SizeOf(B));
    ScanSysEx(S, Frames);
    Check(Length(Frames) = 1, 'one frame detected');
    Check(Frames[0].Offset = 1, 'frame offset');
    Check(Frames[0].Length = 6, 'frame length');
    Check(Frames[0].Terminated, 'frame terminator');
    Check(Frames[0].SevenBitData, '7-bit payload');
    Check(IsRangeValid(0, 9, 9), 'full stream range');
    Check(not IsRangeValid(8, 2, 9), 'out-of-bounds range rejected');
    WriteLn('All scanner tests passed.');
  finally S.Free; end;
end.
