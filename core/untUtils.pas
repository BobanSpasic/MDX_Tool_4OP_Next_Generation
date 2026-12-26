unit untUtils;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

function PosBytes(const ABytes: array of Byte; AStream: TStream;
  AFromPos: Int64 = 0): Int64;
function Printable(C: Char): Char;

implementation

uses untSafeFileUtils;

function PosBytes(const ABytes: array of Byte; AStream: TStream;
  AFromPos: Int64): Int64;
begin
  Result := untSafeFileUtils.PosBytes(ABytes, AStream, AFromPos);
end;

function Printable(C: Char): Char;
begin
  if (Ord(C) > 31) and (Ord(C) < 127) then Result := C
  else Result := #32;
end;

end.
