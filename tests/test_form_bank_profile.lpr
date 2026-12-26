program test_form_bank_profile;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untMQFormBankProfile;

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

var
  S: TMemoryStream;
  Report: TStringList;
  Body: array[0..2] of Byte;
  Name: AnsiString;
begin
  S := TMemoryStream.Create;
  Report := TStringList.Create;
  try
    Body[0] := $F0; Body[1] := $43; Body[2] := $F7;
    Name := 'VoiceName';
    PutID(S, 'FORM'); PutBE32(S, 34); PutID(S, 'BANK');
    PutID(S, 'BODY'); PutBE32(S, 3); S.WriteBuffer(Body, SizeOf(Body)); S.WriteByte(0);
    PutID(S, 'COMM'); PutBE32(S, Length(Name));
    S.WriteBuffer(Name[1], Length(Name)); S.WriteByte(0);
    S.Position := 0;

    ProfileFormBankRecords(S, Report);
    Check(Pos('Format=GenericFORMBANKMetadataProfile', Report.Text) > 0,
      'profile format identified');
    Check(Pos('META bank=0 child=0 id="BODY" offset=20 size=3 sha256=', Report.Text) > 0,
      'BODY metadata and digest reported');
    Check(Pos('META bank=0 child=1 id="COMM" offset=32 size=9 sha256=', Report.Text) > 0,
      'COMM metadata and digest reported');
    Check(Pos('text="VoiceName"', Report.Text) > 0,
      'printable text run reported');
    Check(Pos('FormBankRecords=1', Report.Text) > 0,
      'one bank record reported');

    // Force the bounded path with a deliberately small per-test limit.
    ProfileFormBankRecords(S, Report, 4);
    Check(Pos('sha256=skipped_over_limit', Report.Text) > 0,
      'oversized payload hash is skipped');
    Check(Pos('PRINTABLE_SCAN_SKIPPED', Report.Text) > 0,
      'printable scan is explicitly skipped for oversized payload');

    WriteLn('All FORM BANK metadata profile tests passed.');
  finally
    Report.Free;
    S.Free;
  end;
end.
