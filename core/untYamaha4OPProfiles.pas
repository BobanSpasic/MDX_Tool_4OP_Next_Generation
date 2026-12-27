unit untYamaha4OPProfiles;

{$mode ObjFPC}{$H+}

interface

type
  TYamaha4OPModel = (ymDX21, ymTX81Z, ymDX11, ymV50);

  TYamaha4OPExtensionPolicy = record
    HasACED: Boolean;
    HasACED2: Boolean;
    HasACED3: Boolean;
    HasDelay: Boolean;
    HasEFEDS: Boolean;
  end;

function GetExtensionPolicy(AModel: TYamaha4OPModel): TYamaha4OPExtensionPolicy;
function ModelName(AModel: TYamaha4OPModel): string;
function TryParseModelName(const AText: string; out AModel: TYamaha4OPModel): Boolean;
function GetVCEDParameterRange(AModel: TYamaha4OPModel; AIndex: Integer;
  out AMin, AMax: Byte): Boolean;
function GetACEDParameterRange(AModel: TYamaha4OPModel; AIndex: Integer;
  out AMin, AMax: Byte): Boolean;
function GetACED2ParameterRange(AModel: TYamaha4OPModel; AIndex: Integer;
  out AMin, AMax: Byte): Boolean;

implementation

uses SysUtils;

function GetExtensionPolicy(AModel: TYamaha4OPModel): TYamaha4OPExtensionPolicy;
begin
  Result.HasACED := False;
  Result.HasACED2 := False;
  Result.HasACED3 := False;
  // DELAY and EFEDS are separate Yamaha-family extension formats. These
  // flags describe profile-generated features only; they must never be used
  // to discard source SysEx extensions discovered on an imported voice.
  Result.HasDelay := False;
  Result.HasEFEDS := False;
  case AModel of
    ymDX21: ;
    ymTX81Z: Result.HasACED := True;
    ymDX11:
    begin
      Result.HasACED := True;
      Result.HasACED2 := True;
    end;
    ymV50:
    begin
      Result.HasACED := True;
      Result.HasACED2 := True;
      Result.HasACED3 := True;
    end;
  end;
end;

function ModelName(AModel: TYamaha4OPModel): string;
begin
  case AModel of
    ymDX21: Result := 'Yamaha DX21';
    ymTX81Z: Result := 'Yamaha TX81Z';
    ymDX11: Result := 'Yamaha DX11 / V2';
    ymV50: Result := 'Yamaha V50';
  end;
end;


function TryParseModelName(const AText: string; out AModel: TYamaha4OPModel): Boolean;
var
  S: string;
begin
  S := LowerCase(Trim(AText));
  if Copy(S, 1, 7) = 'yamaha ' then
    Delete(S, 1, 7);
  Result := True;
  if S = 'dx21' then AModel := ymDX21
  else if S = 'tx81z' then AModel := ymTX81Z
  else if (S = 'dx11') or (S = 'v2') or (S = 'dx11/v2') then
    AModel := ymDX11
  else if S = 'v50' then AModel := ymV50
  else
    Result := False;
end;

function GetVCEDParameterRange(AModel: TYamaha4OPModel; AIndex: Integer;
  out AMin, AMax: Byte): Boolean;
var
  OperatorParameter: Integer;
begin
  Result := False;
  AMin := 0;
  AMax := 0;
  if (AIndex < 0) or (AIndex > 92) then Exit;

  // The four operator blocks each contain the same 13 VCED parameters.
  if AIndex <= 51 then
  begin
    OperatorParameter := AIndex mod 13;
    case OperatorParameter of
      0, 1, 2: AMax := 31;                    // AR, D1R, D2R
      3:
        begin
          AMax := 15;
          if AModel <> ymDX21 then AMin := 1; // DX21 manual explicitly allows 0
        end;
      4: AMax := 15;                          // D1L
      5: AMax := 99;                          // level scaling
      6: AMax := 3;                           // rate scaling
      7: AMax := 7;                           // EG bias sensitivity
      8: AMax := 1;                           // AM enable
      9: AMax := 7;                           // key velocity sensitivity
      10: AMax := 99;                         // output level
      11: AMax := 63;                         // oscillator frequency
      12:
        begin
          AMax := 6;
          if AModel = ymDX21 then AMax := 7;  // DX21 detune is 0..7
        end;
    end;
    Result := True;
    Exit;
  end;

  case AIndex of
    52, 53: AMax := 7;                        // algorithm, feedback
    54, 55, 56, 57: AMax := 99;              // LFO speed/delay/depth
    58: AMax := 1;                            // LFO sync
    59: AMax := 3;                            // LFO waveform
    60: AMax := 7;                            // pitch modulation sensitivity
    61:
      begin
        AMax := 3;
        if AModel = ymDX21 then AMax := 7;    // DX21 uses the older 0..7 AMS range
      end;
    62: AMax := 48;                           // transpose
    63: AMax := 1;                            // poly/mono
    64: AMax := 12;                           // pitch bend range
    65: AMax := 1;                            // portamento mode
    66, 67: AMax := 99;                       // portamento time, foot volume
    68, 69, 70: AMax := 1;                    // switches
    71, 72, 73, 74, 76: AMax := 99;          // controller depths
    75:
      begin
        AMax := 99;
        if AModel = ymDX11 then AMax := 100;  // DX11 service table: 0..100
      end;
    77..86:
      begin
        AMin := 32;
        if AModel = ymDX21 then AMin := 0;    // DX21 manual specifies ASCII, not printable-only
        AMax := 127;                          // voice name characters
      end;
    87..92:
      begin
        if AModel = ymTX81Z then Exit;        // explicitly unused on TX81Z
        AMax := 99;
        if (AModel = ymDX21) and (AIndex = 87) then
          AMin := 10;                         // DX21 PEG rate 1 minimum
      end;
  end;
  Result := True;
end;

function GetACEDParameterRange(AModel: TYamaha4OPModel; AIndex: Integer;
  out AMin, AMax: Byte): Boolean;
var
  OperatorParameter: Integer;
begin
  Result := False;
  AMin := 0;
  AMax := 0;
  if (AModel = ymDX21) or (AModel = ymV50) or
     (AIndex < 0) or (AIndex > 22) then Exit;

  if AIndex <= 19 then
  begin
    OperatorParameter := AIndex mod 5;
    case OperatorParameter of
      0: AMax := 1;  // fixed-frequency mode
      1: AMax := 7;  // fixed-frequency range; manual's numeric prose is ambiguous at zero
      2: AMax := 15; // fine frequency
      3: AMax := 7;  // operator waveform
      4: AMax := 3;  // EG shift
    end;
  end
  else
    case AIndex of
      20: AMax := 7;  // pseudo-reverb rate
      21, 22: AMax := 99; // foot controller pitch/amplitude
    end;
  Result := True;
end;

function GetACED2ParameterRange(AModel: TYamaha4OPModel; AIndex: Integer;
  out AMin, AMax: Byte): Boolean;
begin
  Result := False;
  AMin := 0;
  AMax := 0;
  if (AModel <> ymDX11) or (AIndex < 0) or (AIndex > 9) then Exit;
  case AIndex of
    0, 1, 3: AMax := 99;
    2: AMax := 100;
    // Bytes 4..9 are reserved in the DX11 service table. Preserve them,
    // but do not invent semantic ranges for their bit-packed meanings.
    else Exit;
  end;
  Result := True;
end;

end.
