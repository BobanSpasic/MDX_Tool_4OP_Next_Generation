{
 *****************************************************************************
  See the file COPYING.modifiedLGPL.txt, included in this distribution,
  for details about the license.
 *****************************************************************************

 Author: Boban Spasic

 Unit description:
 Class implementing 4OP Voice Bank Data and related functions for 32 Voices.
}

unit unt4OPBank;

{$mode ObjFPC}{$H+}


interface

uses
  Classes, SysUtils, TypInfo, unt4OPVoice;

type
  T4OP_VMEM_BankDump = array [1..32] of T4OP_V50_VMEM_Params;

type
  T4OPBankContainer = class(TPersistent)
  private
    F4OPBankParams: array [1..32] of T4OPVoiceContainer;
  public
    constructor Create;
    destructor Destroy; override;
    function GetVoice(aVoiceNr: integer; var F4OPVoice: T4OPVoiceContainer): boolean;
    function SetVoice(aVoiceNr: integer; var F4OPVoice: T4OPVoiceContainer): boolean;
    procedure LoadBankFromStream(var aStream: TMemoryStream; Position: integer);\n    function TryLoadBankFromStream(AStream: TStream; APosition: Int64): Boolean;
    function GetVoiceName(aVoiceNr: integer): string;
    function SaveBankToSysExFile(aFile: string): boolean;
    function GetChecksum: integer;
    procedure InitBank;
    procedure SysExBankToStream(aCh: integer; var aStream: TMemoryStream);
  end;

implementation

constructor T4OPBankContainer.Create;
var
  i: integer;
begin
  inherited;
  for i := 1 to 32 do
  begin
    F4OPBankParams[i] := T4OPVoiceContainer.Create;
    F4OPBankParams[i].InitVoice;
  end;
end;

destructor T4OPBankContainer.Destroy;
var
  i: integer;
begin
  for i := 32 downto 1 do
    if Assigned(F4OPBankParams[i]) then
      F4OPBankParams[i].Destroy;
  inherited;
end;

function T4OPBankContainer.GetVoice(aVoiceNr: integer;
  var F4OPVoice: T4OPVoiceContainer): boolean;
begin
  if (aVoiceNr > 0) and (aVoiceNr < 33) then
  begin
    if Assigned(F4OPVoice) and Assigned(F4OPBankParams[aVoiceNr]) then
    begin
      F4OPVoice.Set_VMEM_Params(F4OPBankParams[aVoiceNr].Get_VMEM_Params);
      Result := True;
    end
    else
      Result := False;
  end
  else
    Result := False;
end;

function T4OPBankContainer.SetVoice(aVoiceNr: integer;
  var F4OPVoice: T4OPVoiceContainer): boolean;
begin
  if (aVoiceNr > 0) and (aVoiceNr < 33) then
  begin
    F4OPBankParams[aVoiceNr].Set_VMEM_Params(F4OPVoice.Get_VMEM_Params);
    Result := True;
  end
  else
    Result := False;
end;

function T4OPBankContainer.TryLoadBankFromStream(AStream: TStream;
  APosition: Int64): Boolean;
var
  J: Integer;
begin
  Result := False;
  if not Assigned(AStream) then Exit;
  if (APosition < 0) or (APosition > AStream.Size - 4096) then Exit;
  for J := 1 to 32 do
    if not F4OPBankParams[J].Load_VMEM_FromStream(AStream,
      APosition + (J - 1) * 128) then Exit;
  Result := True;
end;

procedure T4OPBankContainer.LoadBankFromStream(var aStream: TMemoryStream;
  Position: integer);
begin
  if not TryLoadBankFromStream(aStream, Position) then
    raise EReadError.Create('Unable to load complete 4096-byte 4OP VMEM bank');
end;

