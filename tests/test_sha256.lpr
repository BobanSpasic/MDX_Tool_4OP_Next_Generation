program test_sha256;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untSHA256;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then raise Exception.Create('FAIL: ' + AMessage);
end;

var
  ABC: array[0..2] of Byte = (Ord('a'), Ord('b'), Ord('c'));
  S: TMemoryStream;
  Data: array of Byte;
  I: Integer;
begin
  Check(SHA256BytesHex([]) =
    'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
    'empty SHA-256 known vector');
  Check(SHA256BytesHex(ABC) =
    'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    'abc SHA-256 known vector');
  SetLength(Data, 1025);
  for I := 0 to High(Data) do Data[I] := (I * 37) and $FF;
  S := TMemoryStream.Create;
  try
    S.WriteBuffer(ABC, SizeOf(ABC));
    S.Position := 1;
    Check(SHA256StreamHex(S) = SHA256BytesHex(ABC), 'stream SHA-256 and position preservation');
    Check(S.Position = 1, 'stream position restored');
    S.Clear;
    S.WriteBuffer(Data[0], Length(Data));
    S.Position := 17;
    Check(SHA256StreamHex(S) = SHA256BytesHex(Data), 'streaming SHA-256 handles multiple blocks and padding');
    Check(S.Position = 17, 'stream position restored after large hash');
  finally
    S.Free;
  end;
  WriteLn('All SHA-256 tests passed.');
end.
