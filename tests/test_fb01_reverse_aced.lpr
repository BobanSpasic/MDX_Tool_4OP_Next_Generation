program test_fb01_reverse_aced;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untFB01Data, untFB01Convert, unt4OPVoice;

var
  VMEM: TFB01VMEM;
  Extensions: T4OP_V50_VCED_Params;
  Voice: TFB01Voice;
  Report: TStringList;
begin
  FillChar(VMEM, SizeOf(VMEM), 0);
  FillChar(Extensions, SizeOf(Extensions), 0);

  // These bytes are supplied by an actual ACED extension frame, not inferred
  // from an ordinary raw VMEM record.
  Extensions.ACED.params[15] := 1; // OP1 fixed-frequency extension
  Extensions.ACED.params[17] := 2; // OP1 fine-frequency extension

  Report := TStringList.Create;
  try
    if not FourOPVMEMToFB01Ex(VMEM, ftmTX81Z, Extensions, True, False,
      Voice, Report) then
      raise Exception.Create('Extension-aware reverse conversion failed');
    if Pos('OP1 fixed/fine extension', Report.Text) = 0 then
      raise Exception.Create('ACED fixed/fine data was not reported for OP1');
    if Pos('full DXconvert transpose compensation is not yet ported',
      Report.Text) = 0 then
      raise Exception.Create('Known fixed/fine conversion limitation was not reported');
  finally
    Report.Free;
  end;

  WriteLn('FB-01 reverse conversion with ACED extension diagnostics passed');
end.
