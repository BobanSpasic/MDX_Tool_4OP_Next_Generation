program test_scanner;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untSysExScanner, untBinaryUtils, untSafeFileUtils;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then raise Exception.Create('FAIL: ' + AMessage);
end;

var
  S: TMemoryStream;
  Frames: TSysExFrames;
  B: array[0..8] of Byte = ($01, $F0, $43, $00, $01, $7F, $F7, $02, $03);
  P: array[0..2] of Byte = ($F0, $43, $F7);
  Q: array[0..1] of Byte = ($F0, $43);\n  Nested: array[0..5] of Byte = ($F0, $43, $01, $F0, $43, $F7);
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
    Check(not SameByteArrays(P, Q), 'different array lengths are unequal');
    Check(SameByteArrays(P, P), 'identical arrays are equal');
    S.Clear;
    S.WriteBuffer(P, SizeOf(P));
    Check(PosBytes(P, S, 0) = 0, 'pattern equal to stream length is found');
    Check(PosBytes(Q, S, 0) = 0, 'prefix pattern is found');
    Check(PosBytes(P, S, 1) = -1, 'out-of-range search returns not found');
    Check(SafeFileName('CON.txt') <> 'CON.txt', 'Windows reserved name is changed');
    Check(SafeFileName('') <> '', 'empty filename has a safe fallback');\n    S.Clear;\n    S.WriteBuffer(Nested, SizeOf(Nested));\n    ScanSysEx(S, Frames, True);\n    Check(Length(Frames) = 2, 'scanner resynchronizes at nested F0');\n    Check(not Frames[0].Terminated, 'first nested frame is marked incomplete');\n    Check(Frames[1].Terminated, 'second nested frame is retained');
    WriteLn('All scanner and utility tests passed.');
  finally S.Free; end;
end.
