program test_mqdriver_formats;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untMQDriverFormats;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then raise Exception.Create('FAIL: ' + AMessage);
end;

procedure PutID(S: TStream; const ID: AnsiString);
begin
  S.WriteBuffer(ID[1], Length(ID));
end;

procedure PutBE32(S: TStream; V: LongWord);
begin
  S.WriteByte((V shr 24) and $FF);
  S.WriteByte((V shr 16) and $FF);
  S.WriteByte((V shr 8) and $FF);
  S.WriteByte(V and $FF);
end;

procedure PutBE16(S: TStream; V: Word);
begin
  S.WriteByte((V shr 8) and $FF);
  S.WriteByte(V and $FF);
end;

procedure PutLE32(S: TStream; V: LongWord);
begin
  S.WriteByte(V and $FF);
  S.WriteByte((V shr 8) and $FF);
  S.WriteByte((V shr 16) and $FF);
  S.WriteByte((V shr 24) and $FF);
end;

var
  S: TMemoryStream;
  L: TStringList;
  Header: array[0..243] of Byte;
begin
  S := TMemoryStream.Create;
  L := TStringList.Create;
  try
    FillChar(Header, SizeOf(Header), 0);
    PutID(S, 'MQTMGLBL');
    PutBE32(S, 248);
    PutLE32(S, 4);
    S.WriteBuffer(Header, SizeOf(Header));
    PutID(S, 'CVER');
    PutBE32(S, 3);
    PutID(S, 'abc');
    PutID(S, '!');
    S.Position := 0;
    InspectMQDriverFile(S, L);
    Check(Pos('Format=MQTMGLBL', L.Text) > 0, 'MQTMGLBL signature detected');
    Check(Pos('VersionFieldLE=4', L.Text) > 0, 'little-endian version field');
    Check(Pos('RECORD 0 ID="CVER" offset=260 size=3', L.Text) > 0,
      'first typed record recognized');
    Check(Pos('OpaqueTailSize=1', L.Text) > 0, 'opaque tail preserved and reported');

    S.Clear;
    PutID(S, 'FORM');
    PutBE32(S, 16);
    PutID(S, 'SYSX');
    PutID(S, 'DATA');
    PutBE32(S, 4);
    S.WriteByte($F0);
    S.WriteByte($43);
    S.WriteByte($01);
    S.WriteByte($F7);
    S.Position := 0;
    InspectMQDriverFile(S, L);
    Check(Pos('Format=SysXDesc', L.Text) > 0, 'SysXDesc resource detected');
    Check(Pos('FormType=SYSX', L.Text) > 0, 'SysXDesc form type detected');
    Check(Pos('ID="DATA"', L.Text) > 0, 'SysXDesc DATA record detected');
    Check(Pos('SysExFrames=1', L.Text) > 0, 'embedded Yamaha SysEx found');

    S.Clear;
    PutID(S, 'FORM');
    PutBE32(S, 64);
    PutID(S, 'SYSX');
    PutID(S, 'DESC');
    PutBE32(S, 4);
    PutBE32(S, 1);
    PutID(S, 'DATA');
    PutBE32(S, 40);
    FillChar(Header, SizeOf(Header), 0);
    S.WriteBuffer(Header, 20);
    PutBE16(S, 2);
    PutBE16(S, 0);
    PutBE32(S, 0);
    PutBE32(S, $00010000);
    PutBE16(S, 6);
    S.WriteByte($F0);
    S.WriteByte($43);
    S.WriteByte($03);
    S.WriteByte($00);
    S.WriteByte($5D);
    S.WriteByte($F7);
    S.Position := 0;
    InspectMQDriverFile(S, L);
    Check(Pos('DescriptorDataRecordCount=1', L.Text) > 0,
      'SysXMap DESC count decoded');
    Check(Pos('SelectorCount=2', L.Text) > 0,
      'SysXMap selector count decoded');
    Check(Pos('raw=0x00010000 fixed16_16_integer=1 fraction=0', L.Text) > 0,
      'SysXMap selector fixed-point candidate reported');
    Check(Pos('TemplateHex=F0 43 03 00 5D F7', L.Text) > 0,
      'SysXMap bounded template decoded');
    Check(Pos('DescriptorCountMatchesDataChunks=True', L.Text) > 0,
      'SysXMap DESC count matches DATA records');

    S.Clear;
    PutID(S, 'FORM');
    PutBE32(S, 12);
    PutID(S, 'SQD3');
    PutID(S, 'STRG');
    PutBE32(S, 0);
    S.Position := 0;
    InspectMQDriverFile(S, L);
    Check(Pos('Format=SQD3STRG', L.Text) > 0, 'SQD3 string resource detected');
    Check(Pos('ID="STRG"', L.Text) > 0, 'SQD3 STRG chunk detected');

    S.Clear;
    PutID(S, 'FORM');
    PutBE32(S, 28);
    PutID(S, 'SYN9');
    PutID(S, 'CHNL');
    PutBE32(S, 4);
    S.WriteByte($08);
    S.WriteByte($0D);
    S.WriteByte($0B);
    S.WriteByte($0B);
    PutID(S, 'SHDR');
    PutBE32(S, 4);
    S.WriteByte(0);
    S.WriteByte(1);
    S.WriteByte(2);
    S.WriteByte(3);
    S.Position := 0;
    InspectMQDriverFile(S, L);
    Check(Pos('Format=SYN9Channel', L.Text) > 0, 'SYN9 channel resource detected');
    Check(Pos('ID="CHNL"', L.Text) > 0, 'SYN9 CHNL record detected');
    Check(Pos('OPAQUE_CHUNK ID="SHDR"', L.Text) > 0,
      'SYN9 SHDR remains explicitly opaque');
    Check(Pos('distinct_byte_values=4 entropy_bits_per_byte=2.0000', L.Text) > 0,
      'SYN9 opaque payload statistics calculated');
    Check(Pos('OpaquePrefixHex=00 01 02 03', L.Text) > 0,
      'SYN9 opaque payload prefix exposed');

    WriteLn('All MQ driver format tests passed.');
  finally
    L.Free;
    S.Free;
  end;
end.
