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
begin
  Check(SHA256BytesHex([]) =
    'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
    'empty SHA-256 known vector');
  Check(SHA256BytesHex(ABC) =
    'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    'abc SHA-256 known vector');
  S := TMemoryStream.Create;
  try
    S.WriteBuffer(ABC, SizeOf(ABC));
    S.Position := 1;
    Check(SHA256StreamHex(S) = SHA256BytesHex(ABC), 'stream SHA-256 and position preservation');
    Check(S.Position = 1, 'stream position restored');
  finally
    S.Free;
  end;
  WriteLn('All SHA-256 tests passed.');
end.
