unit untFB01Convert;

{$mode ObjFPC}{$H+}

{ This conversion unit is part of the separate GPL-3.0-or-later FB-01 tool.
  It implements the documented DXconvert 3.2.5-beta FB-01 -> Yamaha 4OP
  conversion profile. See the converter README and COPYING reference. }

interface

uses Classes, SysUtils, Math, untFB01Data;

type
  TFB01TargetModel = (ftmTX81Z, ftmDX21, ftmDX11, ftmV50);
  TFB01VMEM = array[0..127] of Byte;

function FB01To4OPVMEM(const AVoice: TFB01Voice; ATarget: TFB01TargetModel;
  out AVMEM: TFB01VMEM; AReport: TStrings): Boolean;

implementation

const
  LFS: array[0..99] of Byte = (
    0,31,74,89,106,114,125,133,138,144,148,153,157,161,165,167,
    171,173,176,178,181,184,185,188,189,191,194,195,197,198,200,201,
    203,205,206,207,208,210,211,212,213,214,216,217,218,219,220,221,
    222,223,223,225,226,226,227,228,229,230,231,231,232,233,234,234,
    235,236,237,237,238,238,239,240,240,241,242,242,243,244,244,245,
    246,246,247,247,248,249,249,250,250,251,251,252,252,253,253,253,
    254,255,255,255);
  LFSH: array[0..99] of Byte = (
    0,2,5,7,10,12,15,18,20,23,25,28,30,33,36,38,
    41,43,46,48,51,54,56,59,61,64,67,69,72,74,77,79,
    82,85,87,90,92,95,97,100,103,105,108,110,113,116,118,121,
    123,126,128,131,134,136,139,141,144,146,149,152,154,157,159,162,
    165,167,170,172,175,177,180,183,185,188,190,193,195,198,201,203,
    206,208,211,213,216,219,221,224,226,229,232,234,237,239,242,244,
    247,250,252,255);
  AMD: array[0..99] of Byte = (
    0,0,0,0,0,1,1,1,1,2,2,2,2,3,3,3,
    3,4,4,4,5,5,5,6,6,6,7,7,7,7,8,8,
    8,9,9,9,10,10,10,11,11,12,12,12,13,13,14,14,
    15,15,16,16,17,17,18,18,19,19,20,20,21,21,22,23,
    23,24,25,25,26,27,28,28,29,30,31,32,33,34,35,36,
    37,38,40,41,42,44,45,48,49,51,54,56,60,62,67,70,
    77,86,96,127);
  PMD: array[0..99] of Byte = (
    0,0,2,3,4,5,7,8,9,11,12,13,14,16,17,18,
    20,21,22,23,25,26,27,29,30,31,33,34,35,36,38,39,
    40,42,43,44,45,47,48,49,51,52,53,54,56,57,58,60,
    61,62,63,65,66,67,69,70,71,72,74,75,76,78,79,80,
    82,83,84,85,87,88,89,91,92,93,94,96,97,98,100,101,
    102,103,105,106,107,109,110,111,112,114,115,116,118,119,120,121,
    123,124,125,127);
  FREQ_FB01: array[0..63] of Double = (
    0.5,0.71,0.78,0.87,1.0,1.41,1.57,1.73,
    2.0,2.82,3.14,3.46,3.0,4.24,4.71,5.19,
    4.0,5.65,6.28,6.92,5.0,7.07,7.85,8.65,
    6.0,8.48,9.42,10.38,7.0,9.89,10.99,12.11,
    8.0,11.3,12.56,13.84,9.0,12.72,14.13,15.57,
    10.0,14.1,15.7,17.3,11.0,15.55,17.27,19.03,
    12.0,16.96,18.84,20.76,13.0,18.37,20.41,22.49,
    14.0,19.78,21.98,24.22,15.0,21.2,23.55,25.95);
  FREQ_DX21: array[0..63] of Double = (
    0.5,0.71,0.78,0.87,1.0,1.41,1.57,1.73,
    2.0,2.82,3.0,3.14,3.46,4.0,4.24,4.71,
    5.0,5.19,5.65,6.0,6.28,6.92,7.0,7.07,
    7.85,8.0,8.48,8.65,9.0,9.42,9.89,10.0,
    10.38,10.99,11.0,11.3,12.0,12.11,12.56,12.72,
    13.0,13.84,14.0,14.1,14.13,15.0,15.55,15.57,
    15.7,16.96,17.27,17.3,18.37,18.84,19.03,19.78,
    20.41,20.76,21.2,21.98,22.49,23.55,24.22,25.95);
  OUT_CX5_4OP: array[0..127] of Byte = (
    91,90,89,88,87,86,85,84,83,82,81,80,79,78,77,76,
    75,74,73,72,71,70,69,68,67,66,65,64,63,62,61,60,
    59,58,57,56,55,54,53,52,51,50,49,48,47,46,45,44,
    43,42,41,40,39,38,37,36,35,34,33,32,31,30,29,28,
    27,26,25,24,23,22,21,20,19,19,18,17,17,16,15,14,
    14,13,13,12,12,11,11,10,10,9,9,8,8,7,7,6,
    6,6,5,5,5,4,4,4,3,3,3,3,2,2,2,2,
    1,1,1,1,1,0,0,0,0,0,0,0,0,0,0,0);

function NearestIndex(AValue: Double; const ATable: array of Double): Integer;
var I: Integer; D, Best: Double;
begin
  Result := 0;
  Best := 1.0E100;
  for I := 0 to High(ATable) do
  begin
    D := Abs(AValue - ATable[I]);
    if D < Best then begin Best := D; Result := I end;
  end;
end;

function NearestByteIndex(AValue: Byte; const ATable: array of Byte): Integer;
var I: Integer; D, Best: Integer;
begin
  Result := 0;
  Best := MaxInt;
  for I := 0 to High(ATable) do
  begin
    D := Abs(Integer(AValue) - Integer(ATable[I]));
    if D < Best then begin Best := D; Result := I end;
  end;
end;

function Carrier(AAlgorithm, AOperator: Integer): Boolean;
const
  C: array[0..7,0..3] of Byte = (
    (1,0,0,0),(1,0,0,0),(1,0,0,0),(1,0,0,0),
    (1,0,1,0),(1,1,1,0),(1,1,1,0),(1,1,1,1));
begin
  Result := C[AAlgorithm and 7, AOperator and 3] <> 0;
end;

function TLAdjustment(AAlgorithm, AOperator: Integer): Integer;
const C: array[0..7] of Integer = (0,0,0,0,8,13,13,16);
begin
  if Carrier(AAlgorithm, AOperator) then Result := C[AAlgorithm and 7]
  else Result := 0;
end;

function FB01To4OPVMEM(const AVoice: TFB01Voice; ATarget: TFB01TargetModel;
  out AVMEM: TFB01VMEM; AReport: TStrings): Boolean;
var
  FB: TFB01VoiceData;
  Op, FBBase, VMBase, Alg, Feedback, AME, KVS, LS, LS2, RS, Detune: Integer;
  Mul, IH, FreqIndex, TL, AssignCtrl, TransposeValue, PortValue: Integer;
  NameBlank, AllSame: Boolean;
  I: Integer;
  Freq: Double;
begin
  Result := False;
  FillChar(AVMEM, SizeOf(AVMEM), 0);
  if AReport <> nil then AReport.Clear;
  FB := AVoice.Data;

  NameBlank := True;
  for I := 0 to 6 do
  begin
    if (FB[I] < 32) or (FB[I] > 126) then FB[I] := 32;
    if FB[I] <> 32 then NameBlank := False;
  end;
  AllSame := True;
  for I := 1 to 63 do if FB[I] <> FB[0] then AllSame := False;
  if AllSame and (AReport <> nil) then
    AReport.Add('Input resembles a repeated-byte placeholder voice; values were retained and sanitized, not replaced.');
  if NameBlank and (AReport <> nil) then
    AReport.Add('Voice name is blank; raw parameter values were retained.');

  FB[11] := FB[11] and $78;
  FB[12] := FB[12] and $3F;
  FB[13] := FB[13] and $73;
  FB[14] := FB[14] and $60;
  for Op := 0 to 3 do
  begin
    FBBase := 16 + 8 * Op;
    FB[FBBase] := FB[FBBase] and $7F;
    FB[FBBase + 1] := FB[FBBase + 1] and $F0;
    FB[FBBase + 4] := FB[FBBase + 4] and $DF;
    FB[FBBase + 6] := FB[FBBase + 6] and $DF;
  end;
  FB[59] := FB[59] and $7F;

  Alg := FB[12] and 7;
  Feedback := (FB[12] shr 3) and 7;

  for Op := 0 to 3 do
  begin
    case Op of
      0: begin VMBase := 30; FBBase := 40 end;
      1: begin VMBase := 20; FBBase := 32 end;
      2: begin VMBase := 10; FBBase := 24 end;
    else begin VMBase := 0; FBBase := 16 end;
    end;
    AVMEM[VMBase] := FB[FBBase + 4] and 31;
    AVMEM[VMBase + 1] := FB[FBBase + 5] and 31;
    AVMEM[VMBase + 2] := FB[FBBase + 6] and 31;
    AVMEM[VMBase + 3] := Max(1, FB[FBBase + 7] and 15);
    AVMEM[VMBase + 4] := 15 - (FB[FBBase + 7] shr 4);
    LS := Trunc(6.6 * (FB[FBBase + 2] shr 4));
    if ((FB[FBBase + 1] and $80) <> 0) and (ATarget <> ftmV50) then LS := 0;
    AVMEM[VMBase + 5] := LS;

    AME := (FB[FBBase + 5] shr 7) and 1;
    KVS := (FB[FBBase + 1] shr 4) and 7;
    if AME = 0 then KVS := Max(0, KVS - 4);
    AVMEM[VMBase + 6] := (AME shl 6) + KVS;

    TL := (FB[FBBase] and $7F) + (FB[FBBase + 2] and $0F);
    TL := TL - TLAdjustment(Alg, Op);
    if AME = 1 then Inc(TL, 16);
    if (Alg = 5) and (Op = 3) then Dec(TL, Feedback);
    TL := EnsureRange(TL, 0, 127);
    AVMEM[VMBase + 7] := OUT_CX5_4OP[TL];
    if Carrier(Alg, Op) then Inc(AVMEM[VMBase + 7], 8);

    Mul := FB[FBBase + 3] and 15;
    IH := FB[FBBase + 6] shr 6;
    Freq := FREQ_FB01[4 * Mul + IH];
    FreqIndex := NearestIndex(Freq, FREQ_DX21);
    AVMEM[VMBase + 8] := FreqIndex;

    Detune := (FB[FBBase + 3] shr 4) and 7;
    if Detune > 3 then Detune := -(Detune and 3);
    Inc(Detune, 3);
    LS2 := 0;
    if ATarget = ftmV50 then LS2 := (FB[FBBase + 1] shr 7) and 1;
    RS := (FB[FBBase + 4] shr 6) and 3;
    AVMEM[VMBase + 9] := (LS2 shl 6) + (RS shl 3) + Detune;
  end;

  AVMEM[40] := (Feedback shl 3) + Alg;
  if ((FB[14] shr 5) and 3) = 3 then
    AVMEM[41] := NearestByteIndex(FB[8], LFSH)
  else
    AVMEM[41] := NearestByteIndex(FB[8], LFS);
  AVMEM[44] := NearestByteIndex(FB[9] and $7F, AMD);
  AVMEM[45] := (((FB[13] shr 4) and 7) shl 4) +
               ((FB[13] and 3) shl 2) + ((FB[14] shr 5) and 3);

  TransposeValue := FB[15];
  if TransposeValue > 127 then Dec(TransposeValue, 256);
  Inc(TransposeValue, 24);
  while TransposeValue < 0 do Inc(TransposeValue, 12);
  while TransposeValue > 48 do Dec(TransposeValue, 12);
  AVMEM[46] := TransposeValue;

  AVMEM[47] := FB[$3B] and 15;
  AVMEM[48] := ((FB[$3A] shr 7) shl 3) + 4; // mono flag + sustain
  PortValue := FB[$3A] and $7F;
  AVMEM[49] := Trunc(0.78 * PortValue);

  AssignCtrl := FB[$3B] shr 4;
  case AssignCtrl of
    0: AVMEM[43] := NearestByteIndex(FB[10] and $7F, PMD);
    1: AVMEM[84] := NearestIndex(FB[10] and $7F, PMD);
    2: AVMEM[51] := NearestIndex(FB[10] and $7F, PMD);
    3: AVMEM[53] := NearestIndex(FB[10] and $7F, PMD);
    4: AVMEM[82] := NearestIndex(FB[10] and $7F, PMD);
  else
    if AReport <> nil then AReport.Add(Format('Unrecognized FB-01 pitch modulation controller assignment %d; modulation depth was not routed.', [AssignCtrl]));
  end;

  for I := 0 to 6 do AVMEM[57 + I] := FB[I];
  for I := 64 to 66 do AVMEM[I] := 32;
  Result := True;
end;

end.
