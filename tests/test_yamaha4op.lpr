program test_yamaha4op;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untSysExScanner, untYamaha4OPSysEx;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then raise Exception.Create('FAIL: ' + AMessage);
end;

procedure BuildVCED(S: TMemoryStream; AChecksum: Byte);
var
  I: Integer;
begin
  S.Clear;
  S.WriteByte($F0);
  S.WriteByte($43);
  S.WriteByte($00);
  S.WriteByte($03);
  S.WriteByte($00);
  S.WriteByte($5D); // 93 bytes
  for I := 1 to 93 do S.WriteByte(0);
  S.WriteByte(AChecksum);
  S.WriteByte($F7);
  S.Position := 0;
end;

procedure BuildUnknownExtension(S: TMemoryStream; const AID: RawByteString);
var
  Data: array of Byte;
  I: Integer;
begin
  SetLength(Data, 11);
  for I := 0 to 9 do Data[I] := Ord(AID[I + 1]);
  Data[10] := $35;
  S.Clear;
  S.WriteByte($F0);
  S.WriteByte($43);
  S.WriteByte($00);
  S.WriteByte($7E);
  S.WriteByte(0);
  S.WriteByte(11);
  S.WriteBuffer(Data[0], Length(Data));
  S.WriteByte(YamahaChecksum(Data));
  S.WriteByte($F7);
  S.Position := 0;
end;

var
  S: TMemoryStream;
  Frames: TSysExFrames;
  Dump: TYamaha4OPDump;
begin
  S := TMemoryStream.Create;
  try
    BuildVCED(S, 0);
    ScanSysEx(S, Frames, True);
    Check(Length(Frames) = 1, 'VCED SysEx frame found');
    Check(ParseYamaha4OPFrame(S, Frames[0], Dump), 'Yamaha 4OP dump recognized');
    Check(Dump.Kind = ydkVCED, 'VCED format recognized');
    Check(Dump.DeclaredDataLength = 93, 'VCED data length');
    Check(Dump.Status = ypsValid, 'zero-payload VCED checksum valid');

    BuildVCED(S, 1);
    ScanSysEx(S, Frames, True);
    Check(ParseYamaha4OPFrame(S, Frames[0], Dump), 'bad-checksum VCED still parsed');
    Check(Dump.Status = ypsChecksumMismatch, 'bad checksum diagnosed');

    BuildVCED(S, 0);
    S.Position := 5;
    S.WriteByte($5C); // declared payload now 92 but actual remains 93
    ScanSysEx(S, Frames, True);
    Check(ParseYamaha4OPFrame(S, Frames[0], Dump), 'length mismatch recognized');
    Check(Dump.Status = ypsMalformed, 'length mismatch rejected');

    BuildVCED(S, 0);
    S.Position := 10;
    S.WriteByte($80); // MIDI data bytes must remain 7-bit
    S.Position := 0;
    ScanSysEx(S, Frames, True);
    Check(ParseYamaha4OPFrame(S, Frames[0], Dump), 'high-bit payload recognized');
    Check(Dump.Status = ypsInvalid7BitData,
      'payload byte with status bit set is rejected');

    BuildUnknownExtension(S, 'UNKNOWN001');
    ScanSysEx(S, Frames, True);
    Check((Length(Frames) = 1) and
      ParseYamaha4OPFrame(S, Frames[0], Dump),
      'unrecognized universal extension is retained by generic parser');
    Check((Dump.Kind = ydkUniversalExtension) and
      (Dump.ExtensionID = 'UNKNOWN001') and (Dump.Status = ypsValid),
      'unknown extension identifier, payload and checksum remain inspectable');

    BuildVCED(S, 0);
    S.Size := S.Size - 1; // remove the F7 terminator
    S.Position := 0;
    ScanSysEx(S, Frames, True);
    Check(Length(Frames) = 1, 'unterminated Yamaha frame retained by scanner');
    Check(ParseYamaha4OPFrame(S, Frames[0], Dump), 'truncated Yamaha frame recognized');
    Check(Dump.Status = ypsMalformed, 'truncated Yamaha frame reported malformed');

    WriteLn('All Yamaha 4OP parser tests passed.');
  finally
    S.Free;
  end;
end.
