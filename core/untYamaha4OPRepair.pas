unit untYamaha4OPRepair;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

function RepairYamaha4OPChecksums(AInput, AOutput: TStream;
  AReport: TStrings): Boolean;

implementation

uses untYamaha4OPSysEx;

function RepairYamaha4OPChecksums(AInput, AOutput: TStream;
  AReport: TStrings): Boolean;
var
  Dumps, VerifyDumps: TYamaha4OPDumps;
  I: Integer;
  OldInputPosition: Int64;
  ChecksumOffset: Int64;
  NewChecksum: Byte;
  FoundDump: Boolean;
begin
  Result := False;
  if (not Assigned(AInput)) or (not Assigned(AOutput)) then Exit;
  if AInput = AOutput then
  begin
    if Assigned(AReport) then AReport.Add('Input and output streams must be different');
    Exit;
  end;

  OldInputPosition := AInput.Position;
  try
    ScanYamaha4OP(AInput, Dumps, True);
    FoundDump := Length(Dumps) > 0;
    if not FoundDump then
    begin
      if Assigned(AReport) then AReport.Add('No recognized Yamaha 4OP dump frames found');
      Exit;
    end;

    // Refuse the entire operation if any recognized frame is structurally
    // malformed or has an unsupported format. Never partially repair a file.
    for I := 0 to High(Dumps) do
      if Dumps[I].Status in [ypsMalformed, ypsInvalid7BitData, ypsUnsupported] then
      begin
        if Assigned(AReport) then
          AReport.Add(Format('Refusing repair at offset %d: %s',
            [Dumps[I].Offset, Dumps[I].Detail]));
        Exit;
      end;

    AOutput.Size := 0;
    AInput.Position := 0;
    AOutput.CopyFrom(AInput, AInput.Size);

    for I := 0 to High(Dumps) do
      if Dumps[I].Status = ypsChecksumMismatch then
      begin
        ChecksumOffset := Dumps[I].Offset + Dumps[I].FrameLength - 2;
        NewChecksum := Dumps[I].CalculatedChecksum;
        AOutput.Position := ChecksumOffset;
        AOutput.WriteBuffer(NewChecksum, 1);
        if Assigned(AReport) then
          AReport.Add(Format('Checksum at offset %d: $%.2x -> $%.2x',
            [ChecksumOffset, Dumps[I].Checksum, NewChecksum]));
      end;

    ScanYamaha4OP(AOutput, VerifyDumps, True);
    if Length(VerifyDumps) <> Length(Dumps) then
    begin
      if Assigned(AReport) then AReport.Add('Post-repair verification found a different frame count');
      AOutput.Size := 0;
      Exit;
    end;
    for I := 0 to High(VerifyDumps) do
      if VerifyDumps[I].Status <> ypsValid then
      begin
        if Assigned(AReport) then
          AReport.Add(Format('Post-repair verification failed at offset %d: %s',
            [VerifyDumps[I].Offset, VerifyDumps[I].Detail]));
        AOutput.Size := 0;
        Exit;
      end;
    Result := True;
  finally
    AInput.Position := OldInputPosition;
    AOutput.Position := AOutput.Size;
  end;
end;

end.
