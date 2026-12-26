unit untSHA256;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

function SHA256BytesHex(const AData: array of Byte): string;
function SHA256StreamHex(AStream: TStream): string;

implementation

type
  TSHAState = array[0..7] of LongWord;
  TSHAWords = array[0..63] of LongWord;

const
  K: array[0..63] of LongWord = (
    $428A2F98,$71374491,$B5C0FBCF,$E9B5DBA5,$3956C25B,$59F111F1,$923F82A4,$AB1C5ED5,
    $D807AA98,$12835B01,$243185BE,$550C7DC3,$72BE5D74,$80DEB1FE,$9BDC06A7,$C19BF174,
    $E49B69C1,$EFBE4786,$0FC19DC6,$240CA1CC,$2DE92C6F,$4A7484AA,$5CB0A9DC,$76F988DA,
    $983E5152,$A831C66D,$B00327C8,$BF597FC7,$C6E00BF3,$D5A79147,$06CA6351,$14292967,
    $27B70A85,$2E1B2138,$4D2C6DFC,$53380D13,$650A7354,$766A0ABB,$81C2C92E,$92722C85,
    $A2BFE8A1,$A81A664B,$C24B8B70,$C76C51A3,$D192E819,$D6990624,$F40E3585,$106AA070,
    $19A4C116,$1E376C08,$2748774C,$34B0BCB5,$391C0CB3,$4ED8AA4A,$5B9CCA4F,$682E6FF3,
    $748F82EE,$78A5636F,$84C87814,$8CC70208,$90BEFFFA,$A4506CEB,$BEF9A3F7,$C67178F2
  );

function ROR32(X: LongWord; N: Byte): LongWord; inline;
begin
  Result := (X shr N) or (X shl (32 - N));
end;

function Ch(X, Y, Z: LongWord): LongWord; inline;
begin
  Result := (X and Y) xor ((not X) and Z);
end;

function Maj(X, Y, Z: LongWord): LongWord; inline;
begin
  Result := (X and Y) xor (X and Z) xor (Y and Z);
end;

function BigSigma0(X: LongWord): LongWord; inline;
begin
  Result := ROR32(X, 2) xor ROR32(X, 13) xor ROR32(X, 22);
end;

function BigSigma1(X: LongWord): LongWord; inline;
begin
  Result := ROR32(X, 6) xor ROR32(X, 11) xor ROR32(X, 25);
end;

function SmallSigma0(X: LongWord): LongWord; inline;
begin
  Result := ROR32(X, 7) xor ROR32(X, 18) xor (X shr 3);
end;

function SmallSigma1(X: LongWord): LongWord; inline;
begin
  Result := ROR32(X, 17) xor ROR32(X, 19) xor (X shr 10);
end;

procedure Compress(var H: TSHAState; const Block: array of Byte);
var
  W: TSHAWords;
  A, B, C, D, E, F, G, HH: LongWord;
  T1, T2: LongWord;
  I: Integer;
begin
  for I := 0 to 15 do
    W[I] := (LongWord(Block[I*4]) shl 24) or
      (LongWord(Block[I*4+1]) shl 16) or
      (LongWord(Block[I*4+2]) shl 8) or LongWord(Block[I*4+3]);
  for I := 16 to 63 do
    W[I] := SmallSigma1(W[I-2]) + W[I-7] + SmallSigma0(W[I-15]) + W[I-16];

  A := H[0]; B := H[1]; C := H[2]; D := H[3];
  E := H[4]; F := H[5]; G := H[6]; HH := H[7];
  for I := 0 to 63 do
  begin
    T1 := HH + BigSigma1(E) + Ch(E, F, G) + K[I] + W[I];
    T2 := BigSigma0(A) + Maj(A, B, C);
    HH := G; G := F; F := E; E := D + T1;
    D := C; C := B; B := A; A := T1 + T2;
  end;
  Inc(H[0], A); Inc(H[1], B); Inc(H[2], C); Inc(H[3], D);
  Inc(H[4], E); Inc(H[5], F); Inc(H[6], G); Inc(H[7], HH);
end;

procedure InitState(out H: TSHAState);
begin
  H[0] := $6A09E667; H[1] := $BB67AE85;
  H[2] := $3C6EF372; H[3] := $A54FF53A;
  H[4] := $510E527F; H[5] := $9B05688C;
  H[6] := $1F83D9AB; H[7] := $5BE0CD19;
end;

function StateHex(const H: TSHAState): string;
var I: Integer;
begin
  Result := '';
  for I := 0 to 7 do Result := Result + IntToHex(H[I], 8);
  Result := LowerCase(Result);
end;

function SHA256BytesHex(const AData: array of Byte): string;
var
  H: TSHAState;
  Data: array of Byte;
  OriginalLength, PaddedLength: QWord;
  I, P: SizeInt;
  Block: array[0..63] of Byte;
begin
  InitState(H);
  OriginalLength := Length(AData);
  PaddedLength := OriginalLength + 1;
  while (PaddedLength mod 64) <> 56 do Inc(PaddedLength);
  Inc(PaddedLength, 8);
  SetLength(Data, SizeInt(PaddedLength));
  for I := 0 to High(AData) do Data[I] := AData[I];
  Data[SizeInt(OriginalLength)] := $80;
  for I := 0 to 7 do
    Data[SizeInt(PaddedLength) - 1 - I] :=
      Byte((OriginalLength * 8) shr (I * 8));

  P := 0;
  while P < Length(Data) do
  begin
    Move(Data[P], Block[0], 64);
    Compress(H, Block);
    Inc(P, 64);
  end;
  Result := StateHex(H);
end;

function SHA256StreamHex(AStream: TStream): string;
var
  OldPosition: Int64;
  H: TSHAState;
  Block: array[0..63] of Byte;
  Count, N, I: Integer;
  TotalLength, BitLength: QWord;
begin
  OldPosition := AStream.Position;
  try
    InitState(H);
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
      Block[63 - I] := Byte(BitLength shr (I * 8));
    Compress(H, Block);
    Result := StateHex(H);
  finally
    AStream.Position := OldPosition;
  end;
end;

end.
