unit untYamaha4OPIdentify;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils, untYamaha4OPProfiles, untYamaha4OPSysEx;

type
  TYamaha4OPIdentificationConfidence = (yicUnknown, yicLow, yicModerate,
    yicHigh);

  TYamaha4OPModelIdentification = record
    ModelIdentified: Boolean;
    BestModel: TYamaha4OPModel;
    Confidence: TYamaha4OPIdentificationConfidence;
    Scores: array[TYamaha4OPModel] of Integer;
    VoiceRecordCount: Integer;
    NonInitVoiceCount: Integer;
    InitVoiceCount: Integer;
    HasACED: Boolean;
    HasACED2: Boolean;
    HasACED3: Boolean;
    HasPEGData: Boolean;
    HasDX11PCED: Boolean;
    HasV50PCED: Boolean;
    HasDX11PMEM: Boolean;
    HasV50PMEM: Boolean;
    HasDS55Delay: Boolean;
    HasYSEFEDS: Boolean;
    Evidence: string;
    CandidateSummary: string;
  end;

procedure IdentifyYamaha4OPModel(AStream: TStream;
  const ADumps: TYamaha4OPDumps; out AResult: TYamaha4OPModelIdentification);

implementation

procedure AddEvidence(var AText: string; const AItem: string);
begin
  if AText <> '' then AText := AText + '; ';
  AText := AText + AItem;
end;

function ReadAt(AStream: TStream; AOffset: Int64; out AValue: Byte): Boolean;
begin
  Result := False;
  if (AOffset < 0) or (AOffset >= AStream.Size) then Exit;
  AStream.Position := AOffset;
  Result := AStream.Read(AValue, 1) = 1;
end;

function ReadVoiceName(AStream: TStream; AOffset: Int64;
  ALength: Integer; out AName: string): Boolean;
var
  I: Integer;
  B: Byte;
begin
  Result := False;
  AName := '';
  for I := 0 to ALength - 1 do
  begin
    if not ReadAt(AStream, AOffset + I, B) then Exit;
    if (B < 32) or (B > 126) then Exit;
    AName := AName + Chr(B);
  end;
  AName := UpperCase(Trim(AName));
  Result := True;
end;

procedure CountVoiceName(const AName: string;
  var AResult: TYamaha4OPModelIdentification);
begin
  Inc(AResult.VoiceRecordCount);
  if (AName = 'INIT VOICE') or (AName = 'INIT') then
    Inc(AResult.InitVoiceCount)
  else if AName <> '' then
    Inc(AResult.NonInitVoiceCount);
end;

function ModelScore(const AResult: TYamaha4OPModelIdentification;
  AModel: TYamaha4OPModel): Integer;
begin
  Result := AResult.Scores[AModel];
end;

procedure IdentifyYamaha4OPModel(AStream: TStream;
  const ADumps: TYamaha4OPDumps; out AResult: TYamaha4OPModelIdentification);
var
  I, J, BestScore, SecondScore: Integer;
  D: TYamaha4OPDump;
  ID: string;
  B: Byte;
  NameText: string;
  PegNonZero, PegDiffFromInit: Boolean;
  InitPeg: array[0..5] of Byte;
  M, Best: TYamaha4OPModel;
  CandidateText: string;
begin
  AResult := Default(TYamaha4OPModelIdentification);
  AResult.BestModel := ymDX21;
  AResult.Confidence := yicUnknown;
  InitPeg[0] := 99; InitPeg[1] := 99; InitPeg[2] := 99;
  InitPeg[3] := 50; InitPeg[4] := 50; InitPeg[5] := 50;

  for I := 0 to High(ADumps) do
  begin
    D := ADumps[I];
    if (D.Status <> ypsValid) and
       (D.Kind <> ydkV50BlockAnnouncement) then Continue;

    case D.Kind of
      ydkVCED:
      begin
        if ReadVoiceName(AStream, D.Offset + 6 + 77, 10, NameText) then
          CountVoiceName(NameText, AResult);
        PegNonZero := False;
        PegDiffFromInit := False;
        for J := 0 to 5 do
          if ReadAt(AStream, D.Offset + 6 + 87 + J, B) then
          begin
            if B <> 0 then PegNonZero := True;
            if B <> InitPeg[J] then PegDiffFromInit := True;
          end;
        // The six PEG bytes are physically present in the common 93-byte
        // VCED layout even for models without PEG. Treat only non-zero,
        // non-initialized values as evidence of actively edited PEG data.
        if PegNonZero and PegDiffFromInit then AResult.HasPEGData := True;
      end;
      ydkVMEM:
      begin
        for J := 0 to 31 do
          if ReadVoiceName(AStream, D.Offset + 6 + Int64(J) * 128 + 57,
            10, NameText) then
            CountVoiceName(NameText, AResult);
      end;
      ydkUniversalExtension:
      begin
        ID := D.ExtensionID;
        if ID = 'LM  8976AE' then AResult.HasACED := True
        else if ID = 'LM  8023AE' then AResult.HasACED2 := True
        else if ID = 'LM  8073AE' then AResult.HasACED3 := True
        else if ID = 'LM  8976PE' then AResult.HasDX11PCED := True
        else if ID = 'LM  8073PE' then AResult.HasV50PCED := True
        else if ID = 'LM  8976PM' then AResult.HasDX11PMEM := True
        else if ID = 'LM  8073PM' then AResult.HasV50PMEM := True
        else if ID = 'LM  8054DL' then AResult.HasDS55Delay := True
        else if ID = 'LM  8036EF' then AResult.HasYSEFEDS := True;
      end;
      ydkV50BlockAnnouncement:
      begin
        Inc(AResult.Scores[ymV50], 50);
        AddEvidence(AResult.Evidence, 'V50 block-announcement SysEx structure');
      end;
    end;
  end;

  // ACED is shared by later 4-OP instruments and is not a unique
  // TX81Z provenance marker. Keep it as a family-level candidate only.
  // Stronger model-exclusive Yamaha universal extension identifiers follow.
  if AResult.HasACED3 then
  begin
    Inc(AResult.Scores[ymV50], 100);
    AddEvidence(AResult.Evidence, 'ACED3 (LM  8073AE) identifies V50 voice extensions');
  end;
  if AResult.HasACED2 then
  begin
    Inc(AResult.Scores[ymDX11], 35);
    Inc(AResult.Scores[ymV50], 35);
    AddEvidence(AResult.Evidence, 'ACED2 (LM  8023AE) indicates DX11/V50-generation voice data; it does not distinguish those models');
  end;
  if AResult.HasACED then
  begin
    Inc(AResult.Scores[ymTX81Z], 30);
    Inc(AResult.Scores[ymDX11], 25);
    Inc(AResult.Scores[ymV50], 20);
    AddEvidence(AResult.Evidence, 'ACED (LM  8976AE) indicates Yamaha 4-OP extended voice data; shared use prevents unique model identification');
  end;
  if AResult.HasDX11PCED or AResult.HasDX11PMEM then
  begin
    Inc(AResult.Scores[ymDX11], 75);
    AddEvidence(AResult.Evidence, 'DX11 performance extension (PCED/PMEM) found');
  end;
  if AResult.HasV50PCED or AResult.HasV50PMEM then
  begin
    Inc(AResult.Scores[ymV50], 85);
    AddEvidence(AResult.Evidence, 'V50 performance extension (PCED2/PMEM2) found');
  end;
  if AResult.HasPEGData then
  begin
    Inc(AResult.Scores[ymDX11], 25);
    Inc(AResult.Scores[ymV50], 25);
    AddEvidence(AResult.Evidence, 'VCED pitch-envelope-generator bytes are populated (consistent with DX11/V50 generation, not unique to either model)');
  end;

  if AResult.HasDS55Delay then
    AddEvidence(AResult.Evidence, 'DS-55 DELAY extension found; indicates DS-55-family data, not a 4-OP model by itself');
  if AResult.HasYSEFEDS then
    AddEvidence(AResult.Evidence, 'YS EFEDS extension found; indicates YS-Series data, not a 4-OP model by itself');

  // Record counts are useful structural evidence, but are deliberately weak:
  // users and librarians can freely assemble banks from different instruments.
  if (AResult.VoiceRecordCount > 0) then
  begin
    AddEvidence(AResult.Evidence, Format('%d voice record(s): %d non-INIT, %d INIT',
      [AResult.VoiceRecordCount, AResult.NonInitVoiceCount, AResult.InitVoiceCount]));
    if (AResult.VoiceRecordCount = 100) and
       (AResult.NonInitVoiceCount >= 80) then
    begin
      begin
        // Collection size is a weak clue only: librarian exports and hand-
        // assembled sets can combine voices from different instruments.
        // Record it as a low-weight V50 candidate, never as unique proof.
        Inc(AResult.Scores[ymV50], 15);
        AddEvidence(AResult.Evidence, '100 voice records with at least 80 non-INIT names weakly favor a V50-sized collection; librarian exports and assembled banks make this non-identifying');
      end;
    end
    else if (AResult.VoiceRecordCount = 32) then
      AddEvidence(AResult.Evidence, '32-record bank geometry is shared by several 4-OP models; not model-exclusive');
  end;

  Best := ymDX21;
  BestScore := -1;
  SecondScore := -1;
  for M := Low(TYamaha4OPModel) to High(TYamaha4OPModel) do
  begin
    if ModelScore(AResult, M) > BestScore then
    begin
      SecondScore := BestScore;
      BestScore := ModelScore(AResult, M);
      Best := M;
    end
    else if ModelScore(AResult, M) > SecondScore then
      SecondScore := ModelScore(AResult, M);
  end;

  AResult.BestModel := Best;
  if BestScore >= 75 then AResult.Confidence := yicHigh
  else if BestScore >= 35 then AResult.Confidence := yicModerate
  else if BestScore > 0 then AResult.Confidence := yicLow
  else AResult.Confidence := yicUnknown;

  // Do not force a model when the evidence is only VCED or shared bank geometry.
  AResult.ModelIdentified := (BestScore >= 35) and
    ((BestScore - SecondScore) >= 15);
  if not AResult.ModelIdentified then
  begin
    AResult.Confidence := yicUnknown;
    AddEvidence(AResult.Evidence, 'model not uniquely identifiable from the available SysEx evidence');
  end;

  CandidateText := '';
  for M := Low(TYamaha4OPModel) to High(TYamaha4OPModel) do
  begin
    if CandidateText <> '' then CandidateText := CandidateText + ', ';
    CandidateText := CandidateText + ModelName(M) + '=' +
      IntToStr(ModelScore(AResult, M));
  end;
  AResult.CandidateSummary := CandidateText;
  if AResult.Evidence = '' then
    AResult.Evidence := 'No model-specific voice/performance extensions were found';
end;

end.
