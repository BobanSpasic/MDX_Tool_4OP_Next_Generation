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

procedure WriteBytes4(const AName: string; const A, B, C, D: Byte);
var S: TFileStream;
  V: array[0..3] of Byte;
begin
  V[0] := A; V[1] := B; V[2] := C; V[3] := D;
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
    WriteBytes(IncludeTrailingPathDelimiter(Dir) + 'chunk_0003_BODY.payload.bin', 7, 9, 3);
    WriteBytes(IncludeTrailingPathDelimiter(Dir) + 'chunk_0004_BODY.payload.bin', 7, 9, 3);
    WriteBytes4(IncludeTrailingPathDelimiter(Dir) + 'chunk_0005_BODY.payload.bin', 1, 2, 3, 4);
    CompareFormBankPayloadDirectory(Dir, Report);
    Check(Pos('GROUP id="BODY" size=3 files=5 invariant_positions=1 variable_positions=2', Report.Text) > 0,
      'same-length group byte-position comparison');
    Check((Pos('VARIABLE id="BODY" size=3 offset=1 values="$02 $09"', Report.Text) > 0) or
      (Pos('VARIABLE id="BODY" size=3 offset=1 values="$09 $02"', Report.Text) > 0),
      'variable position values reported');
    Check(Pos('DUPLICATE id="BODY" size=3', Report.Text) > 0,
      'duplicate payloads detected by byte comparison');
    Check((Pos('chunk_0003_BODY.payload.bin', Report.Text) > 0) and
      (Pos('chunk_0004_BODY.payload.bin', Report.Text) > 0),
      'duplicate pair not involving the first group member is detected');
    Check(Pos('GROUP id="BODY" size=4 files=1 invariant_positions=4 variable_positions=0', Report.Text) > 0,
      'singleton size group is retained in the report');
    Check(Pos('MEMBER id="BODY" size=3 file="' +
      IncludeTrailingPathDelimiter(Dir) + 'chunk_0003_BODY.payload.bin"', Report.Text) > 0,
      'comparison cohort lists its source payload files');
    Check(Pos('ComparisonComplete=True', Report.Text) > 0,
      'comparison completion marker');

    CompareFormBankPayloadDirectory(Dir, Report, 3);
    Check(Pos('PayloadFiles=5', Report.Text) > 0,
      'payload above configured size limit is excluded safely');
    Check(Pos('reason="over_size_limit_or_read_error"', Report.Text) > 0,
      'skipped payload is explicitly reported');

    WriteLn('All FORM BANK corpus comparison tests passed.');
  finally
    Report.Free;
    DeleteFile(IncludeTrailingPathDelimiter(Dir) + 'chunk_0000_BODY.payload.bin');
    DeleteFile(IncludeTrailingPathDelimiter(Dir) + 'chunk_0001_BODY.payload.bin');
    DeleteFile(IncludeTrailingPathDelimiter(Dir) + 'chunk_0002_BODY.payload.bin');
    DeleteFile(IncludeTrailingPathDelimiter(Dir) + 'chunk_0003_BODY.payload.bin');
    DeleteFile(IncludeTrailingPathDelimiter(Dir) + 'chunk_0004_BODY.payload.bin');
    DeleteFile(IncludeTrailingPathDelimiter(Dir) + 'chunk_0005_BODY.payload.bin');
    RemoveDir(Dir);
  end;
end.
