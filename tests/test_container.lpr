program test_container;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untContainerScanner;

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
  C: TContainerChunks;
  Wrap: array[0..3] of AnsiChar = ('W', 'R', 'A', 'P');
begin
  S := TMemoryStream.Create;
  try
    PutID(S, 'FORM');
    PutBE32(S, 16);
    PutID(S, 'TEST');
    PutID(S, 'BODY');
    PutBE32(S, 3);
    S.WriteByte($11);
    S.WriteByte($22);
    S.WriteByte($33);
    S.WriteByte(0); // IFF even-byte padding
    ScanChunkContainers(S, C);
    Check(Length(C) = 2, 'FORM root and BODY child found');
    Check(C[0].ID = 'FORM', 'root form ID');
    Check(C[1].ID = 'BODY', 'body chunk ID');
    Check(C[1].DataSize = 3, 'body payload length');
    Check(C[1].ParentIndex = 0, 'body parent relationship');

    S.Clear;
    S.WriteBuffer(Wrap, SizeOf(Wrap));
    PutID(S, 'FORM');
    PutBE32(S, 16);
    PutID(S, 'TEST');
    PutID(S, 'BODY');
    PutBE32(S, 3);
    S.WriteByte($11);
    S.WriteByte($22);
    S.WriteByte($33);
    S.WriteByte(0);
    ScanChunkContainers(S, C);
    Check(Length(C) = 2, 'embedded FORM and BODY found in opaque wrapper');
    Check(C[0].Offset = 4, 'embedded FORM offset');
    Check(C[1].ID = 'BODY', 'embedded BODY payload found');

    S.Clear;
    PutID(S, 'RIFX');
    PutBE32(S, 14);
    PutID(S, 'WAVE'); // RIFF/RIFX form type
    PutID(S, 'TEST');
    S.WriteByte(0); S.WriteByte(0); S.WriteByte(0); S.WriteByte(1);
    S.WriteByte($55);
    S.WriteByte(0); // even-byte padding
    ScanChunkContainers(S, C);
    Check(Length(C) = 2, 'RIFX root and child chunk found');
    Check(C[0].ID = 'RIFX', 'RIFX root ID');
    Check(C[1].DataSize = 1, 'RIFX big-endian child length');
    // Sound Quest library samples contain odd-length FORM records without
    // the optional IFF pad byte. The following sibling must still be found.
    S.Clear;
    PutID(S, 'LIST');
    PutBE32(S, 23);
    PutID(S, '    ');
    PutID(S, 'ODD!');
    PutBE32(S, 3);
    S.WriteByte($41); S.WriteByte($42); S.WriteByte($43);
    PutID(S, 'NEXT');
    PutBE32(S, 0);
    ScanChunkContainers(S, C);
    Check(Length(C) = 3, 'unpadded odd-length child and following sibling found');
    Check(C[1].ID = 'ODD!', 'odd-length chunk ID');
    Check(C[2].ID = 'NEXT', 'sibling after unpadded odd-length chunk');
    Check(C[1].DataSize = 3, 'odd-length chunk payload size');

    // A malformed child must be reported without reading beyond its parent.
    S.Clear;
    PutID(S, 'LIST');
    PutBE32(S, 12);
    PutID(S, '    ');
    PutID(S, 'BODY');
    PutBE32(S, $FFFFFFFF);
    ScanChunkContainers(S, C);
    Check(Length(C) = 2, 'malformed child header is retained as a warning');
    Check(C[1].Warning = 'Declared chunk size exceeds parent boundary',
      'oversized child is bounded by parent');

    // A truncated file-level container is not accepted as a valid root.
    S.Clear;
    PutID(S, 'FORM');
    PutBE32(S, 1024);
    PutID(S, 'TEST');
    ScanChunkContainers(S, C);
    Check(Length(C) = 0, 'truncated root container is rejected');

    WriteLn('All container tests passed.');
  finally
    S.Free;
  end;
end.
