{
 *****************************************************************************
  See the file COPYING.modifiedLGPL.txt, included in this distribution,
  for details about the license.
 *****************************************************************************
 Author: Boban Spasic
 Ported into MDX_Tool_4OP_Next_Generation. Original project source:
 https://github.com/BobanSpasic/MDX_Tool_4OP
}

unit unt4OPBank;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils, unt4OPVoice, untYamaha4OPProfiles;

type
  T4OP_VMEM_BankDump = array[1..32] of T4OP_V50_VMEM_Params;

  T4OPBankContainer = class(TPersistent)
  private
    F4OPBankParams: array[1..32] of T4OPVoiceContainer;
    FModel: TYamaha4OPModel;
    procedure SetModel(AModel: TYamaha4OPModel);
  public
    constructor Create;
    destructor Destroy; override;
    function GetVoice(AVoiceNr: Integer; var AVoice: T4OPVoiceContainer): Boolean;
    function SetVoice(AVoiceNr: Integer; var AVoice: T4OPVoiceContainer): Boolean;
    function TryLoadBankFromStream(AStream: TMemoryStream; APosition: Int64): Boolean;
    procedure LoadBankFromStream(var AStream: TMemoryStream; APosition: Integer);
    function GetVoiceName(AVoiceNr: Integer): string;
    function SaveBankToSysExFile(const AFileName: string): Boolean;
    function GetChecksum: Integer;
    procedure InitBank;
    procedure SysExBankToStream(AChannel: Integer; var AStream: TMemoryStream);
    property Model: TYamaha4OPModel read FModel write SetModel;
  end;

implementation

constructor T4OPBankContainer.Create;
var
  I: Integer;
begin
  inherited Create;
  FModel := ymV50; // Preserve the original default interpretation.
  for I := 1 to 32 do
  begin
    F4OPBankParams[I] := T4OPVoiceContainer.Create;
    F4OPBankParams[I].InitVoice;
  end;
end;

destructor T4OPBankContainer.Destroy;
var
  I: Integer;
begin
  for I := 32 downto 1 do
    FreeAndNil(F4OPBankParams[I]);
  inherited Destroy;
end;

function T4OPBankContainer.GetVoice(AVoiceNr: Integer;
  var AVoice: T4OPVoiceContainer): Boolean;
begin
  Result := False;
  if (AVoiceNr < 1) or (AVoiceNr > 32) or not Assigned(AVoice) then Exit;
  AVoice.Model := FModel;
  AVoice.Set_VMEM_Params(F4OPBankParams[AVoiceNr].Get_VMEM_Params);
  Result := True;
end;

function T4OPBankContainer.SetVoice(AVoiceNr: Integer;
  var AVoice: T4OPVoiceContainer): Boolean;
begin
  Result := False;
  if (AVoiceNr < 1) or (AVoiceNr > 32) or not Assigned(AVoice) then Exit;
  F4OPBankParams[AVoiceNr].Model := FModel;
  F4OPBankParams[AVoiceNr].Set_VMEM_Params(AVoice.Get_VMEM_Params);
  Result := True;
end;

function T4OPBankContainer.TryLoadBankFromStream(AStream: TMemoryStream;
  APosition: Int64): Boolean;
var
  TempVoices: array[1..32] of T4OPVoiceContainer;
  I: Integer;
  B: Byte;
begin
  Result := False;
  if not Assigned(AStream) then Exit;
  if (APosition < 0) or (APosition > AStream.Size - 4096) then Exit;

  // A packed Yamaha bulk payload must be 7-bit clean before decoding.
  AStream.Position := APosition;
  for I := 1 to 4096 do
  begin
    if AStream.Read(B, 1) <> 1 then Exit;
    if B > $7F then Exit;
  end;

  for I := 1 to 32 do TempVoices[I] := nil;
  try
    for I := 1 to 32 do
    begin
      TempVoices[I] := T4OPVoiceContainer.Create;
      TempVoices[I].InitVoice;
      TempVoices[I].Model := FModel;
      if not TempVoices[I].Load_VMEM_FromStream(AStream,
        APosition + Int64(I - 1) * 128) then Exit;
    end;
    for I := 1 to 32 do
      F4OPBankParams[I].Set_VMEM_Params(TempVoices[I].Get_VMEM_Params);
    Result := True;
  finally
    for I := 1 to 32 do
      FreeAndNil(TempVoices[I]);
  end;
end;

procedure T4OPBankContainer.LoadBankFromStream(var AStream: TMemoryStream;
  APosition: Integer);
begin
  if not TryLoadBankFromStream(AStream, APosition) then
    raise EReadError.Create('Unable to load complete 4096-byte 4OP VMEM bank');
end;

function T4OPBankContainer.GetVoiceName(AVoiceNr: Integer): string;
begin
  if (AVoiceNr >= 1) and (AVoiceNr <= 32) then
    Result := F4OPBankParams[AVoiceNr].GetVoiceName
  else
    Result := '';
end;

function T4OPBankContainer.SaveBankToSysExFile(const AFileName: string): Boolean;
var
  S: TMemoryStream;
begin
  Result := False;
  S := TMemoryStream.Create;
  try
    SysExBankToStream(1, S);
    S.SaveToFile(AFileName);
    Result := True;
  finally
    S.Free;
  end;
end;

function T4OPBankContainer.GetChecksum: Integer;
var
  I: Integer;
  Sum: QWord;
begin
  Sum := 0;
  for I := 1 to 32 do
    Inc(Sum, QWord(F4OPBankParams[I].GetChecksumPart));
  Result := (128 - (Sum and $7F)) and $7F;
end;

procedure T4OPBankContainer.SetModel(AModel: TYamaha4OPModel);
var
  I: Integer;
begin
  FModel := AModel;
  for I := 1 to 32 do
    F4OPBankParams[I].Model := AModel;
end;

procedure T4OPBankContainer.InitBank;
var
  I: Integer;
begin
  for I := 1 to 32 do
  begin
    F4OPBankParams[I].InitVoice;
    F4OPBankParams[I].Model := FModel;
  end;
end;

procedure T4OPBankContainer.SysExBankToStream(AChannel: Integer;
  var AStream: TMemoryStream);
var
  I: Integer;
begin
  if (AChannel < 1) or (AChannel > 16) then
    raise ERangeError.Create('MIDI channel must be between 1 and 16');
  if not Assigned(AStream) then
    raise EArgumentNilException.Create('Output stream is nil');

  AStream.Clear;
  AStream.WriteByte($F0);
  AStream.WriteByte($43);
  AStream.WriteByte(AChannel - 1);
  AStream.WriteByte($04);
  AStream.WriteByte($20);
  AStream.WriteByte($00);
  for I := 1 to 32 do
    if not F4OPBankParams[I].Save_VMEM_ToStream(AStream) then
      raise EWriteError.CreateFmt('Unable to serialize voice %d', [I]);
  AStream.WriteByte(GetChecksum);
  AStream.WriteByte($F7);
end;

end.
