unit untSHA256;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

function SHA256BytesHex(const AData: array of Byte): string;
function SHA256StreamHex(AStream: TStream): string;
var
  OldPosition: Int64;
  H: TSHAState;
  Block: array[0..63] of Byte;
  Count, N, I: Integer;
  TotalLength: QWord;
  BitLength: QWord;
begin
  OldPosition := AStream.Position;
  try
    H[0] := $6A09E667; H[1] := $BB67AE85;
    H[2] := $3C6EF372; H[3] := $A54FF53A;
    H[4] := $510E527F; H[5] := $9B05688C;
    H[6] := $1F83D9AB; H[7] := $5BE0CD19;
    TotalLength := 0;

    AStream.Position := 0;
    while True do
    begin
      Count := 0;
      while Count < SizeOf(Block) do
      begin
        N := AStream.Read(Block[Count], SizeOf(Block) - Count);
        if N <= 0 then Break;
        Inc(Count, N);
      end;
      if Count = SizeOf(Block) then
      begin
        Compress(H, Block);
        Inc(TotalLength, 64);
      end
      else
      begin
        Inc(TotalLength, Count);
        Break;
      end;
    end;

    Block[Count] := $80;
    Inc(Count);
    if Count > 56 then
    begin
      while Count < 64 do begin Block[Count] := 0; Inc(Count); end;
      Compress(H, Block);
      Count := 0;
    end;
    while Count < 56 do begin Block[Count] := 0; Inc(Count); end;
    BitLength := TotalLength * 8;
    for I := 0 to 7 do
    begin
      Block[63 - I] := Byte(BitLength shr (I * 8));
    end;
    Compress(H, Block);

    Result := '';
    for I := 0 to 7 do Result := Result + IntToHex(H[I], 8);
    Result := LowerCase(Result);
  finally
    AStream.Position := OldPosition;
  end;
end;

end.
