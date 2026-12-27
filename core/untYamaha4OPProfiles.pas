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

end.
