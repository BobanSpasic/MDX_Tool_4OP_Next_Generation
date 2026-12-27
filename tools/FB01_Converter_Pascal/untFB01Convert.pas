unit untFB01Convert;

{$mode ObjFPC}{$H+}

{ This conversion unit is part of the separate GPL-3.0-or-later FB-01 tool.
  It ports the DXconvert 3.2.5-beta FB01/fourop conversion profile.
  Original FB-to-DX7 conversion work: Sean Bolton; Python port and
  improvements: Martin Tarenskeen. Preserve the GPL-3.0-or-later terms. }

interface

uses Classes, SysUtils, Math, untFB01Data, unt4OPVoice, untYamaha4OPProfiles;

type
  TFB01TargetModel = (ftmTX81Z, ftmDX21, ftmDX11, ftmV50);
  TFB01VMEM = array[0..127] of Byte;

function FB01To4OPVMEM(const AVoice: TFB01Voice; ATarget: TFB01TargetModel;
  out AVMEM: TFB01VMEM; AReport: TStrings): Boolean;
function FourOPVMEMToFB01(const AVMEM: TFB01VMEM; ATarget: TFB01TargetModel;
  out AVoice: TFB01Voice; AReport: TStrings): Boolean;
function FourOPVMEMToFB01Ex(const AVMEM: TFB01VMEM; ATarget: TFB01TargetModel;
  const AExtensions: T4OP_V50_VCED_Params; AHasACED, AHasACED2: Boolean;
  out AVoice: TFB01Voice; AReport: TStrings): Boolean;
function FB01FromTFI(const AData: array of Byte; const AFileName: string;
  out AVoice: TFB01Voice; out AError: string): Boolean;
function FB01FromVGI(const AData: array of Byte; const AFileName: string;
  out AVoice: TFB01Voice; out AError: string): Boolean;

implementation

const
  INIT_FB01: array[0..63] of Byte = (
    83,105,110,101,87,97,118,0,205,128,0,120,0,0,64,0,
    127,0,0,1,31,128,0,15,127,0,0,1,31,128,0,15,
    127,0,0,1,31,128,0,15,0,0,0,1,31,128,0,15,
    0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0);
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
  INIT_VMM: array[0..127] of Byte = (
    31,31,0,15,15,0,0,0,4,3,31,31,0,15,15,0,
    0,0,4,3,31,31,0,15,15,0,0,0,4,3,31,31,
    0,15,15,0,0,90,4,3,0,35,0,0,0,98,24,4,
    4,0,40,50,0,0,0,50,0,73,78,73,84,32,86,79,
    73,67,69,99,99,99,50,50,50,0,0,0,0,0,0,0,
    0,0,0,0,0,0,0,0,0,0,0,0,0,50,0,50,
    100,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
    0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0);
  DT1_MAP: array[0..7] of Byte = (7,6,5,0,1,2,3,4);
  VCAD_MAP: array[0..3] of Integer = (39,13,26,0);
  FREQ_MAP: array[0..3] of Integer = (50,24,37,11);
  FBBASE_MAP: array[0..3] of Integer = (40,32,24,16);
  ACED_FIXED_MAP: array[0..3] of Integer = (15,5,10,0);
  ACED_FINE_MAP: array[0..3] of Integer = (17,7,12,2);
  OUT_4OP_CX5: array[0..99] of Byte = (
    119,114,110,106,102,99,96,94,92,90,
    88,86,84,82,80,78,77,76,74,73,
    71,70,69,68,67,66,65,64,63,62,
    61,60,59,58,57,56,55,54,53,52,
    51,50,49,48,47,46,45,44,43,42,
    41,40,39,38,37,36,35,34,33,32,
    31,30,29,28,27,26,25,24,23,22,
    21,20,19,18,17,16,15,14,13,12,
    11,10,9,8,7,6,5,4,3,2,
    1,0,0,0,0,0,0,0,0,0);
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

function NearestIndexExpo(AValue: Double; const ATable: array of Double): Integer;
var I: Integer; D, Best: Double;
begin
  Result := 0;
  if AValue <= 0 then Exit;
  Best := 1.0E100;
  for I := 0 to High(ATable) do
  begin
    if ATable[I] <= 0 then Continue;
    D := Abs(Ln(ATable[I] / AValue));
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
  for I := 0 to 127 do AVMEM[I] := INIT_VMM[I];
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
      1: begin VMBase := 10; FBBase := 32 end;
      2: begin VMBase := 20; FBBase := 24 end;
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
    1: AVMEM[84] := NearestByteIndex(FB[10] and $7F, PMD);
    2: AVMEM[51] := NearestByteIndex(FB[10] and $7F, PMD);
    3: AVMEM[53] := NearestByteIndex(FB[10] and $7F, PMD);
    4: AVMEM[82] := NearestByteIndex(FB[10] and $7F, PMD);
  else
    if AReport <> nil then AReport.Add(Format('Unrecognized FB-01 pitch modulation controller assignment %d; modulation depth was not routed.', [AssignCtrl]));
  end;

  for I := 0 to 6 do AVMEM[57 + I] := FB[I];
  for I := 64 to 66 do AVMEM[I] := 32;
  Result := True;
end;


function TargetToYamahaModel(ATarget: TFB01TargetModel): TYamaha4OPModel;
begin
  case ATarget of
    ftmDX21: Result := ymDX21;
    ftmDX11: Result := ymDX11;
    ftmV50: Result := ymV50;
  else
    Result := ymTX81Z;
  end;
end;

function FourOPVMEMToFB01(const AVMEM: TFB01VMEM; ATarget: TFB01TargetModel;
  out AVoice: TFB01Voice; AReport: TStrings): Boolean;
var
  EmptyExtensions: T4OP_V50_VCED_Params;
begin
  FillChar(EmptyExtensions, SizeOf(EmptyExtensions), 0);
  Result := FourOPVMEMToFB01Ex(AVMEM, ATarget, EmptyExtensions, False, False,
    AVoice, AReport);
end;

function FourOPVMEMToFB01Ex(const AVMEM: TFB01VMEM; ATarget: TFB01TargetModel;
  const AExtensions: T4OP_V50_VCED_Params; AHasACED, AHasACED2: Boolean;
  out AVoice: TFB01Voice; AReport: TStrings): Boolean;
var
  S: TMemoryStream;
  C: T4OPVoiceContainer;
  Params: T4OP_V50_VCED_Params;
  VCD: T4OP_VCED_Dump;
  ACED: T4OP_ACED_Dump;
  ACED2: T4OP_ACED2_Dump;
  Op, VCAD, FBBase, FixedIndex, FineIndex: Integer;
  Alg, FBL, TL, TLAdj, AME, KVS, LS, RS, AR, D1R, D2R, RR, SL: Integer;
  FreqIndex, CRSTableIndex, MUL, DT1, DT2, CTRL, I: Integer;
  TransposeValue, PortTime: Integer;
  Freq: Double;
  VoiceName, OpName: string;
  NameChars: array[0..6] of Char;
  HasFineOrFixed: Boolean;
  MaxCtrl: array[0..4] of Integer;
begin
  Result := False;
  FillChar(AVoice, SizeOf(AVoice), 0);
  if AReport <> nil then AReport.Clear;
  S := TMemoryStream.Create;
  C := T4OPVoiceContainer.Create;
  try
    try
      S.WriteBuffer(AVMEM[0], SizeOf(AVMEM));
      S.Position := 0;
      C.Model := TargetToYamahaModel(ATarget);
      if not C.Load_VMEM_FromStream(S, 0) then
      begin
        if AReport <> nil then AReport.Add('Unable to decode the 128-byte Yamaha 4OP VMEM record.');
        Exit;
      end;
      Params := C.Get_VCED_Params;
      if AHasACED then Params.ACED := AExtensions.ACED;
      if AHasACED2 then Params.ACED2 := AExtensions.ACED2;
      VCD := Params.VCED.params;
      ACED := Params.ACED.params;
      ACED2 := Params.ACED2.params;
      if not AHasACED then FillChar(ACED, SizeOf(ACED), 0);
      if not AHasACED2 then FillChar(ACED2, SizeOf(ACED2), 0);

      VoiceName := '';
      for I := 77 to 86 do
        if (VCD[I] >= 32) and (VCD[I] <= 126) then VoiceName := VoiceName + Chr(VCD[I]);
      VoiceName := Trim(VoiceName);
      for I := 1 to 7 do
        if Length(VoiceName) > 7 then
          case I of
            1: VoiceName := StringReplace(VoiceName, ' ', '', [rfReplaceAll]);
            2: VoiceName := StringReplace(VoiceName, '.', '', [rfReplaceAll]);
            3: VoiceName := StringReplace(VoiceName, '-', '', [rfReplaceAll]);
            4: VoiceName := StringReplace(VoiceName, '_', '', [rfReplaceAll]);
            5: VoiceName := StringReplace(VoiceName, '*', '', [rfReplaceAll]);
            6: VoiceName := StringReplace(VoiceName, '<', '', [rfReplaceAll]);
            7: VoiceName := StringReplace(VoiceName, '>', '', [rfReplaceAll]);
          end;
      if Length(VoiceName) > 7 then SetLength(VoiceName, 7);
      for I := 0 to 6 do
      begin
        NameChars[I] := ' ';
        if I < Length(VoiceName) then NameChars[I] := VoiceName[I + 1];
        AVoice.Data[I] := Ord(NameChars[I]);
      end;

      if VCD[59] = 3 then AVoice.Data[8] := LFSH[VCD[54] mod 100]
      else AVoice.Data[8] := LFS[VCD[54] mod 100];
      AVoice.Data[9] := 128 + AMD[VCD[57] mod 100];
      AVoice.Data[10] := ((VCD[58] and 1) shl 7) + PMD[VCD[56] mod 100];
      AVoice.Data[11] := $78;
      Alg := VCD[52] and 7;
      FBL := VCD[53] and 7;
      AVoice.Data[12] := $C0 + (FBL shl 3) + Alg;
      AVoice.Data[13] := ((VCD[60] and 7) shl 4) + (VCD[61] and 3);
      AVoice.Data[14] := (VCD[59] and 3) shl 5;
      TransposeValue := Integer(VCD[62]) - 24;
      if TransposeValue < 0 then Inc(TransposeValue, 256);
      AVoice.Data[15] := Byte(TransposeValue);
      PortTime := Trunc(1.28 * VCD[66]);
      AVoice.Data[$3A] := ((VCD[63] and 1) shl 7) + EnsureRange(PortTime, 0, 127);

      if VCD[56] > 0 then CTRL := 0
      else
      begin
        MaxCtrl[0] := VCD[56];
        MaxCtrl[1] := ACED2[0];
        MaxCtrl[2] := VCD[71];
        MaxCtrl[3] := VCD[73];
        MaxCtrl[4] := ACED[21];
        CTRL := 0;
        for I := 1 to 4 do if MaxCtrl[I] > MaxCtrl[CTRL] then CTRL := I;
      end;
      AVoice.Data[$3B] := (CTRL shl 4) + (VCD[64] and 15);

      HasFineOrFixed := False;
      for Op := 0 to 3 do
      begin
        VCAD := VCAD_MAP[Op];
        FBBase := FBBASE_MAP[Op];
        FixedIndex := ACED_FIXED_MAP[Op];
        FineIndex := ACED_FINE_MAP[Op];
        if AHasACED and ((AExtensions.ACED.params[FixedIndex] <> 0) or
          (AExtensions.ACED.params[FineIndex] <> 0)) then
        begin
          HasFineOrFixed := True;
          case Op of
            0: OpName := 'OP1';
            1: OpName := 'OP2';
            2: OpName := 'OP3';
          else
            OpName := 'OP4';
          end;
          if AReport <> nil then
            AReport.Add(Format('%s fixed/fine extension: ACED[%d]=$%.2x, ACED[%d]=$%.2x; nearest FB-01 ratio selected.',
              [OpName, FixedIndex, AExtensions.ACED.params[FixedIndex], FineIndex,
               AExtensions.ACED.params[FineIndex]]));
        end;

        TL := OUT_4OP_CX5[VCD[10 + VCAD] mod 100];
        if (Alg = 5) and (Op = 3) then Inc(TL, FBL);
        TLAdj := TLAdjustment(Alg, Op);
        AME := VCD[8 + VCAD] and 1;
        if AME = 1 then Dec(TL, 16);
        if TL > 127 then TLAdj := (TL - 127) + TLAdj;
        if TL < 0 then Inc(TLAdj, TL);
        TLAdj := EnsureRange(TLAdj, 0, 15);
        TL := EnsureRange(TL, 0, 127);

        FreqIndex := VCD[FREQ_MAP[Op]] and 63;
        Freq := FREQ_DX21[FreqIndex];
        CRSTableIndex := NearestIndexExpo(Freq, FREQ_FB01);
        MUL := (CRSTableIndex shr 2) and 15;
        DT2 := CRSTableIndex and 3;
        DT1 := DT1_MAP[VCD[12 + VCAD] and 7];
        KVS := VCD[9 + VCAD];
        if KVS > 7 then KVS := 0;
        LS := Round(0.152 * VCD[5 + VCAD]);
        RS := VCD[6 + VCAD] and 3;
        AR := VCD[0 + VCAD] and 31;
        D1R := VCD[1 + VCAD] and 31;
        D2R := VCD[2 + VCAD] and 31;
        RR := VCD[3 + VCAD] and 15;
        SL := (15 - (VCD[4 + VCAD] and 15)) and 15;

        AVoice.Data[FBBase] := TL;
        AVoice.Data[FBBase + 1] := (((ACED2[8] shr (3 - Op)) and 1) shl 7) + (KVS shl 4);
        AVoice.Data[FBBase + 2] := (LS shl 4) + TLAdj;
        AVoice.Data[FBBase + 3] := (DT1 shl 4) + MUL;
        AVoice.Data[FBBase + 4] := (RS shl 6) + AR;
        AVoice.Data[FBBase + 5] := (AME shl 7) + D1R;
        AVoice.Data[FBBase + 6] := (DT2 shl 6) + D2R;
        AVoice.Data[FBBase + 7] := (SL shl 4) + RR;
      end;

      if HasFineOrFixed and (AReport <> nil) then
        AReport.Add('Loss warning: fixed-frequency and/or fine-ratio ACED operator data is reduced to the nearest standard FB-01 ratio. The full DXconvert transpose compensation is not yet ported.');
      if AReport <> nil then
      begin
        AReport.Add('Converted 128-byte Yamaha 4OP VMEM to a 64-byte FB-01 voice.');
        AReport.Add('Algorithm ' + IntToStr(Alg + 1) + ', feedback ' + IntToStr(FBL) + '.');
      end;
      Result := True;
    except
      on E: Exception do
      begin
        if AReport <> nil then AReport.Add('Conversion failed: ' + E.Message);
        Result := False;
      end;
    end;
  finally
    C.Free;
    S.Free;
  end;
end;


function FB01FromTFI(const AData: array of Byte; const AFileName: string;
  out AVoice: TFB01Voice; out AError: string): Boolean;
var
  Op, FBBase, DataBase, I: Integer;
  VoiceName: string;
begin
  Result := False;
  AError := '';
  FillChar(AVoice, SizeOf(AVoice), 0);
  if Length(AData) <> 42 then
  begin
    AError := Format('TFI input must be exactly 42 bytes; received %d', [Length(AData)]);
    Exit;
  end;
  AVoice.Data := INIT_FB01;
  VoiceName := ChangeFileExt(ExtractFileName(AFileName), '');
  for I := 0 to 6 do
  begin
    AVoice.Data[I] := 32;
    if I < Length(VoiceName) then
      if (Ord(VoiceName[I + 1]) >= 32) and (Ord(VoiceName[I + 1]) <= 126) then
        AVoice.Data[I] := Ord(VoiceName[I + 1]);
  end;
  AVoice.Data[12] := ((AData[1] and 7) shl 3) + (AData[0] and 7);
  for Op := 0 to 3 do
  begin
    case Op of
      0: FBBase := 16;
      1: FBBase := 32;
      2: FBBase := 24;
    else
      FBBase := 40;
    end;
    DataBase := 10 * Op + 2;
    AVoice.Data[FBBase] := AData[DataBase + 2];
    AVoice.Data[FBBase + 3] := (AData[DataBase + 1] shl 4) + AData[DataBase];
    AVoice.Data[FBBase + 4] := (AData[DataBase + 3] shl 6) + AData[DataBase + 4];
    AVoice.Data[FBBase + 5] := AData[DataBase + 5];
    AVoice.Data[FBBase + 6] := AData[DataBase + 6];
    AVoice.Data[FBBase + 7] := (AData[DataBase + 8] shl 4) + AData[DataBase + 7];
  end;
  Result := True;
end;

function FB01FromVGI(const AData: array of Byte; const AFileName: string;
  out AVoice: TFB01Voice; out AError: string): Boolean;
var TFI: TBytes;
begin
  Result := False;
  AError := '';
  if Length(AData) <> 43 then
  begin
    AError := Format('VGI input must be exactly 43 bytes; received %d', [Length(AData)]);
    Exit;
  end;
  SetLength(TFI, 42);
  TFI[0] := AData[0];
  TFI[1] := AData[1];
  Move(AData[3], TFI[2], 40);
  if not FB01FromTFI(TFI, AFileName, AVoice, AError) then Exit;
  AVoice.Data[13] := AData[2];
  Result := True;
end;

end.
