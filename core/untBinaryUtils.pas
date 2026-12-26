unit untBinaryUtils;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

function ReadFourCC(AStream: TStream; AOffset: Int64; out AValue: AnsiString): Boolean;
function SafeAdd(A, B: Int64; out R: Int64): Boolean;
function IsRangeValid(AOffset, ALength, ATotal: Int64): Boolean;

implementation

function SafeAdd(A, B: Int64; out R: Int64): Boolean;
begin
  Result := False;
  R := 0;
  if (A < 0) or (B < 0) or (A > High(Int64) - B) then Exit;
  R := A + B;
  Result := True;
end;

function IsRangeValid(AOffset, ALength, ATotal: Int64): Boolean;
var
  LEnd: Int64;
begin
  Result := SafeAdd(AOffset, ALength, LEnd) and (AOffset <= ATotal) and
    (LEnd <= ATotal);
end;

function ReadFourCC(AStream: TStream; AOffset: Int64; out AValue: AnsiString): Boolean;
var
  B: array[0..3] of AnsiChar;
begin
  AValue := '';
  Result := False;
  if not IsRangeValid(AOffset, 4, AStream.Size) then Exit;
  AStream.Position := AOffset;
  if AStream.Read(B, SizeOf(B)) <> SizeOf(B) then Exit;
  SetString(AValue, PAnsiChar(@B[0]), 4);
  Result := True;
end;

end.
