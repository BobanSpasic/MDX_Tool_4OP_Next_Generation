program test_form_bank_extract;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untMQFormBankExtract;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then raise Exception.Create('FAIL: ' + AMessage);
end;

procedure PutBE32(S: TStream; V: LongWord);
begin
  S.WriteByte((V shr 24) and $FF);
  S.WriteByte((V shr 16) and $FF);
  S.WriteByte((V shr 8) and $FF);
  S.WriteByte(V and $FF);
end;

procedure PutID(S: TStream; const ID: AnsiString);
begin
  S.WriteBuffer(ID[1], 4);
end;

function ReadFileBytes(const AName: string): TBytes;
var F: TFileStream;
begin
  Result := nil;
  F := TFileStream.Create(AName, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Result, F.Size);
    if F.Size > 0 then F.ReadBuffer(Result[0], F.Size);
  finally
    F.Free;
  end;
end;

var
  S: TMemoryStream;
  Report: TStringList;
  Dir, BankFile, ChildFile, PayloadFile: string;
  BankBytes, ChildBytes, PayloadBytes: TBytes;
begin
  S := TMemoryStream.Create;
  Report := TStringList.Create;
  Dir := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'mq_form_bank_test';
  try
    ForceDirectories(Dir);
    PutID(S, 'FORM');
    PutBE32(S, 16); // form type + BODY chunk + pad
    PutID(S, 'BANK');
    PutID(S, 'BODY');
    PutBE32(S, 3);
    S.WriteByte($F0);
    S.WriteByte($43);
    S.WriteByte($F7);
    S.WriteByte(0);
    S.Position := 0;

    ExtractFormBankRecords(S, Dir, Report);
    Check(Pos('FormBankRecords=1', Report.Text) > 0,
      'one FORM BANK record reported');
    Check(Pos('BANK_CHUNK bank=0 index=0 id="BODY"', Report.Text) > 0,
      'BODY child reported');

    BankFile := Dir + PathDelim + 'bank_0000' + PathDelim + 'bank_record.form';
    ChildFile := Dir + PathDelim + 'bank_0000' + PathDelim + 'chunks' +
      PathDelim + 'chunk_0000_BODY.bin';
    Check(FileExists(BankFile), 'raw FORM BANK record exported');
    Check(FileExists(ChildFile), 'raw child chunk exported');
    PayloadFile := Dir + PathDelim + 'bank_0000' + PathDelim + 'payloads' +
      PathDelim + 'chunk_0000_BODY.payload.bin';
    Check(FileExists(PayloadFile), 'raw child payload exported separately');
    BankBytes := ReadFileBytes(BankFile);
    ChildBytes := ReadFileBytes(ChildFile);
    PayloadBytes := ReadFileBytes(PayloadFile);
    Check(Length(BankBytes) = S.Size, 'bank record byte length preserved');
    Check((Length(ChildBytes) = 11) and (ChildBytes[0] = Ord('B')) and
      (ChildBytes[4] = 0) and (ChildBytes[8] = $F0) and
      (ChildBytes[9] = $43) and (ChildBytes[10] = $F7),
      'child chunk header and payload preserved');
    Check((Length(PayloadBytes) = 3) and (PayloadBytes[0] = $F0) and
      (PayloadBytes[1] = $43) and (PayloadBytes[2] = $F7),
      'child payload exported without chunk header');

    WriteLn('All FORM BANK extraction tests passed.');
  finally
    Report.Free;
    S.Free;
  end;
end.
