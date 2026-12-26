program test_form_bank_compare;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untMQFormBankCompare;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then raise Exception.Create('FAIL: ' + AMessage);
end;

procedure WriteBytes(const AName: string; const A, B, C: Byte);
var S: TFileStream;
  V: array[0..2] of Byte;
begin
  V[0] := A; V[1] := B; V[2] := C;
  S := TFileStream.Create(AName, fmCreate);
  try S.WriteBuffer(V, SizeOf(V)); finally S.Free; end;
end;

var
  Dir: string;
  Report: TStringList;
begin
  Dir := GetTempDir(False) + 'mq_form_bank_compare_test';
  ForceDirectories(Dir);
  Report := TStringList.Create;
  try
    WriteBytes(IncludeTrailingPathDelimiter(Dir) + 'chunk_0000_BODY.payload.bin', 1, 2, 3);
    WriteBytes(IncludeTrailingPathDelimiter(Dir) + 'chunk_0001_BODY.payload.bin', 1, 9, 3);
    WriteBytes(IncludeTrailingPathDelimiter(Dir) + 'chunk_0002_BODY.payload.bin', 1, 2, 3);
    CompareFormBankPayloadDirectory(Dir, Report);
    Check(Pos('GROUP id="BODY" size=3 files=3 invariant_positions=2 variable_positions=1', Report.Text) > 0,
      'same-length group byte-position comparison');
    Check(Pos('VARIABLE id="BODY" size=3 offset=1 values="$02 $09"', Report.Text) > 0,
      'variable position values reported');
    Check(Pos('DUPLICATE id="BODY" size=3', Report.Text) > 0,
      'duplicate payloads detected by byte comparison');
    Check(Pos('ComparisonComplete=True', Report.Text) > 0,
      'comparison completion marker');
    WriteLn('All FORM BANK corpus comparison tests passed.');
  finally
    Report.Free;
    DeleteFile(IncludeTrailingPathDelimiter(Dir) + 'chunk_0000_BODY.payload.bin');
    DeleteFile(IncludeTrailingPathDelimiter(Dir) + 'chunk_0001_BODY.payload.bin');
    DeleteFile(IncludeTrailingPathDelimiter(Dir) + 'chunk_0002_BODY.payload.bin');
    RemoveDir(Dir);
  end;
end.
