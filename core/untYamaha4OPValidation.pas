unit untYamaha4OPValidation;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils, untYamaha4OPProfiles, unt4OPVoice;

function ValidateV50VoiceBlocks(const VCED, ACED, ACED2, ACED3: array of Byte;
  AHasACED, AHasACED2, AHasACED3: Boolean; AReport: TStrings): Boolean;
function ValidateV50VCEDStream(AStream: TStream; AFrameOffset: Int64;
  AReport: TStrings): Boolean;
function NormalizeV50Voice(AVoice: T4OPVoiceContainer;
  AReport: TStrings): Boolean;

implementation

uses untParConst;

function IsReservedV50Parameter(AType: TTypeMatrix; AIndex: Integer): Boolean;
begin
  // Reserved V50 extension bytes are opaque and must survive normalization.
  case AType of
    V50ACED2: Result := AIndex = 9;
    V50ACED3: Result := AIndex >= 8;
    else Result := False;
  end;
end;

procedure CheckBlock(const AValues: array of Byte; AType: TTypeMatrix;
  const ANames: array of string; const ALabel: string; AReport: TStrings;
  var AValid: Boolean);
var
  MinValues, MaxValues: array of Byte;
  I: Integer;
begin
  SetLength(MinValues, Length(AValues));
  SetLength(MaxValues, Length(AValues));
  if not GetDefinedValues(AType, fMin, MinValues) or
     not GetDefinedValues(AType, fMax, MaxValues) then
  begin
    if Assigned(AReport) then AReport.Add(ALabel + ': parameter range table unavailable');
    AValid := False;
    Exit;
  end;
  for I := 0 to High(AValues) do
  begin
    if IsReservedV50Parameter(AType, I) then Continue;
    if (AValues[I] < MinValues[I]) or (AValues[I] > MaxValues[I]) then
    begin
      AValid := False;
      if Assigned(AReport) then
        if I <= High(ANames) then
          AReport.Add(Format('%s parameter %s at index %d is %d; allowed %d..%d',
            [ALabel, ANames[I], I, AValues[I], MinValues[I], MaxValues[I]]))
        else
          AReport.Add(Format('%s parameter at index %d is %d; allowed %d..%d',
            [ALabel, I, AValues[I], MinValues[I], MaxValues[I]]));
    end;
  end;
end;

procedure ClampBlock(var AValues: array of Byte; AType: TTypeMatrix;
  const ANames: array of string; const ALabel: string; AReport: TStrings);
var
  MinValues, MaxValues: array of Byte;
  I: Integer;
  OldValue: Byte;
begin
  SetLength(MinValues, Length(AValues));
  SetLength(MaxValues, Length(AValues));
  if not GetDefinedValues(AType, fMin, MinValues) or
     not GetDefinedValues(AType, fMax, MaxValues) then
    raise Exception.Create(ALabel + ': parameter range table unavailable');
  for I := 0 to High(AValues) do
  begin
    if IsReservedV50Parameter(AType, I) then Continue;
    OldValue := AValues[I];
    if AValues[I] < MinValues[I] then AValues[I] := MinValues[I];
    if AValues[I] > MaxValues[I] then AValues[I] := MaxValues[I];
    if (OldValue <> AValues[I]) and Assigned(AReport) then
      if I <= High(ANames) then
        AReport.Add(Format('%s %s[%d]: %d -> %d',
          [ALabel, ANames[I], I, OldValue, AValues[I]]))
      else
        AReport.Add(Format('%s[%d]: %d -> %d',
          [ALabel, I, OldValue, AValues[I]]));
  end;
end;

function ValidateV50VoiceBlocks(const VCED, ACED, ACED2, ACED3: array of Byte;
  AHasACED, AHasACED2, AHasACED3: Boolean; AReport: TStrings): Boolean;
var
  Names: array of string;
  I: Integer;
begin
  Result := True;
  if Length(VCED) <> 93 then
  begin
    if Assigned(AReport) then
      AReport.Add(Format('VCED block must contain 93 bytes, got %d', [Length(VCED)]));
    Result := False;
  end
  else
  begin
    SetLength(Names, 93);
    for I := 0 to 92 do Names[I] := V50_VCED_NAMES[I, 0];
    CheckBlock(VCED, V50VCED, Names, 'VCED', AReport, Result);
  end;

  if AHasACED then
  begin
    if Length(ACED) <> 23 then
    begin
      if Assigned(AReport) then
        AReport.Add(Format('ACED block must contain 23 bytes, got %d', [Length(ACED)]));
      Result := False;
    end
    else
    begin
      SetLength(Names, 23);
      for I := 0 to 22 do Names[I] := V50_ACED_NAMES[I, 0];
      CheckBlock(ACED, V50ACED, Names, 'ACED', AReport, Result);
    end;
  end;

  if AHasACED2 then
  begin
    if Length(ACED2) <> 10 then
    begin
      if Assigned(AReport) then
        AReport.Add(Format('ACED2 block must contain 10 bytes, got %d', [Length(ACED2)]));
      Result := False;
    end
    else
    begin
      SetLength(Names, 10);
      for I := 0 to 9 do Names[I] := V50_ACED2_NAMES[I, 0];
      CheckBlock(ACED2, V50ACED2, Names, 'ACED2', AReport, Result);
    end;
  end;

  if AHasACED3 then
  begin
    if Length(ACED3) <> 20 then
    begin
      if Assigned(AReport) then
        AReport.Add(Format('ACED3 block must contain 20 bytes, got %d', [Length(ACED3)]));
      Result := False;
    end
    else
    begin
      SetLength(Names, 20);
      for I := 0 to 19 do Names[I] := V50_ACED3_NAMES[I, 0];
      CheckBlock(ACED3, V50ACED3, Names, 'ACED3', AReport, Result);
    end;
  end;
end;

function ValidateV50VCEDStream(AStream: TStream; AFrameOffset: Int64;
  AReport: TStrings): Boolean;
var
  VCED: array[0..92] of Byte;
  EmptyBlock: array of Byte;
  I: Integer;
begin
  Result := False;
  if (AFrameOffset < 0) or (AFrameOffset > AStream.Size - 101) then
  begin
    if Assigned(AReport) then AReport.Add('VCED frame extends beyond stream boundary');
    Exit;
  end;
  SetLength(EmptyBlock, 0);
  AStream.Position := AFrameOffset + 6;
  for I := 0 to High(VCED) do
    if AStream.Read(VCED[I], 1) <> 1 then
    begin
      if Assigned(AReport) then
        AReport.Add('Unexpected end of stream while reading VCED payload');
      Exit;
    end;
  Result := ValidateV50VoiceBlocks(VCED, EmptyBlock, EmptyBlock, EmptyBlock,
    False, False, False, AReport);
end;

function NormalizeV50Voice(AVoice: T4OPVoiceContainer;
  AReport: TStrings): Boolean;
var
  P: T4OP_V50_VCED_Params;
  VCEDData: array[0..92] of Byte;
  Names: array of string;
  I: Integer;
begin
  Result := False;
  if not Assigned(AVoice) then Exit;
  if AVoice.Model <> ymV50 then
  begin
    if Assigned(AReport) then
      AReport.Add('V50 normalization refused: selected model is not V50');
    Exit;
  end;
  P := AVoice.Get_VCED_Params;

  SetLength(Names, 93);
  for I := 0 to 92 do
  begin
    Names[I] := V50_VCED_NAMES[I, 0];
    VCEDData[I] := P.VCED.params[I];
  end;
  ClampBlock(VCEDData, V50VCED, Names, 'VCED', AReport);
  for I := 0 to 92 do P.VCED.params[I] := VCEDData[I];

  SetLength(Names, 23);
  for I := 0 to 22 do Names[I] := V50_ACED_NAMES[I, 0];
  ClampBlock(P.ACED.params, V50ACED, Names, 'ACED', AReport);

  SetLength(Names, 10);
  for I := 0 to 9 do Names[I] := V50_ACED2_NAMES[I, 0];
  ClampBlock(P.ACED2.params, V50ACED2, Names, 'ACED2', AReport);

  SetLength(Names, 20);
  for I := 0 to 19 do Names[I] := V50_ACED3_NAMES[I, 0];
  ClampBlock(P.ACED3.params, V50ACED3, Names, 'ACED3', AReport);

  // Deliberately do not touch P.DELAY or P.EFEDS. They are not V50 voice
  // extension blocks and belong to other Yamaha product families.
  Result := AVoice.Set_VCED_Params(P);
end;

end.
