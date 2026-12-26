program test_yamaha_repair;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untYamaha4OPRepair, untYamaha4OPSysEx;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then raise Exception.Create('FAIL: ' + AMessage);
end;

procedure BuildBadVCED(S: TMemoryStream);
var I: Integer;
begin
  S.Clear;
  S.WriteByte($AA); S.WriteByte($BB);
  S.WriteByte($F0); S.WriteByte($43); S.WriteByte($00);
  S.WriteByte($03); S.WriteByte($00); S.WriteByte($5D);
  for I := 1 to 93 do S.WriteByte(0);
  S.WriteByte(1); // wrong checksum; expected zero for this payload
  S.WriteByte($F7);
  S.WriteByte($CC);
  S.Position := 0;
end;

var
  Input, Output, BadInput, BadOutput: TMemoryStream;
  Report: TStringList;
  Dumps: TYamaha4OPDumps;
  B: Byte;
begin
  Input := TMemoryStream.Create;
  Output := TMemoryStream.Create;
  BadInput := TMemoryStream.Create;
  BadOutput := TMemoryStream.Create;
  Report := TStringList.Create;
  try
    BuildBadVCED(Input);
    Check(RepairYamaha4OPChecksums(Input, Output, Report),
      'checksum-only repair succeeds for structurally valid frame');
    Check(Output.Size = Input.Size, 'repair preserves total file length');
    Check(Report.Count = 1, 'repair reports one changed checksum');
    Output.Position := 0;
    Check(Output.ReadByte = $AA, 'prefix byte preserved');
    Check(Output.ReadByte = $BB, 'second prefix byte preserved');
    Output.Position := 101;
    B := Output.ReadByte;
    Check(B = 0, 'checksum byte corrected');
    Output.Position := Output.Size - 1;
    Check(Output.ReadByte = $CC, 'trailing byte preserved');
    ScanYamaha4OP(Output, Dumps, True);
    Check((Length(Dumps) = 1) and (Dumps[0].Status = ypsValid),
      'repaired frame passes independent verification');

    BuildBadVCED(BadInput);
    BadInput.Position := 7;
    BadInput.WriteByte($5C); // corrupt declared length
    BadInput.Position := 0;
    Report.Clear;
    Check(not RepairYamaha4OPChecksums(BadInput, BadOutput, Report),
      'malformed frame is not repaired');
    Check(BadOutput.Size = 0, 'malformed input does not produce partial output');
    WriteLn('All conservative Yamaha repair tests passed.');
  finally
    Report.Free; BadOutput.Free; BadInput.Free; Output.Free; Input.Free;
  end;
end.
