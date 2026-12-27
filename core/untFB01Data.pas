unit untFB01Data;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

const
  FB01_VOICE_SIZE = 64;
  FB01_BANK_VOICES = 48;
  FB01_BANK_SIZE = FB01_VOICE_SIZE * FB01_BANK_VOICES;
  FB01_NAME_SIZE = 7;

type
  TFB01VoiceData = array[0..FB01_VOICE_SIZE - 1] of Byte;
  TFB01Voice = record
    Data: TFB01VoiceData;
  end;
  TFB01VoiceArray = array of TFB01Voice;

function FB01VoiceName(const AVoice: TFB01Voice): string;
function FB01LoadRaw(const AFileName: string; out AVoices: TFB01VoiceArray;
  out AError: string): Boolean;
function FB01SaveRaw(const AFileName: string; const AVoices: TFB01VoiceArray;
  out AError: string): Boolean;
function FB01ReadRawStream(AStream: TStream; out AVoices: TFB01VoiceArray;
  out AError: string): Boolean;
function FB01WriteRawStream(AStream: TStream; const AVoices: TFB01VoiceArray;
  out AError: string): Boolean;

implementation

function FB01VoiceName(const AVoice: TFB01Voice): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to FB01_NAME_SIZE - 1 do
    if AVoice.Data[I] in [32..126] then
      Result := Result + Chr(AVoice.Data[I])
    else
      Result := Result + ' ';
  Result := Trim(Result);
end;

function FB01ReadRawStream(AStream: TStream; out AVoices: TFB01VoiceArray;
  out AError: string): Boolean;
var
  Count, I: Integer;
begin
  SetLength(AVoices, 0);
  AError := '';
  Result := False;
  if AStream = nil then
  begin
    AError := 'Input stream is nil';
    Exit;
  end;
  if (AStream.Size = 0) or ((AStream.Size mod FB01_VOICE_SIZE) <> 0) then
  begin
    AError := Format('Raw FB-01 data must contain complete 64-byte voices; size=%d',
      [AStream.Size]);
    Exit;
  end;
  Count := AStream.Size div FB01_VOICE_SIZE;
  if Count > 65535 then
  begin
    AError := 'Refusing an implausibly large raw FB-01 file';
    Exit;
  end;
  SetLength(AVoices, Count);
  AStream.Position := 0;
  for I := 0 to Count - 1 do
    if AStream.Read(AVoices[I].Data, FB01_VOICE_SIZE) <> FB01_VOICE_SIZE then
    begin
      SetLength(AVoices, 0);
      AError := Format('Truncated raw voice record at index %d', [I]);
      Exit;
    end;
  Result := True;
end;

function FB01WriteRawStream(AStream: TStream; const AVoices: TFB01VoiceArray;
  out AError: string): Boolean;
var
  I: Integer;
begin
  AError := '';
  Result := False;
  if AStream = nil then
  begin
    AError := 'Output stream is nil';
    Exit;
  end;
  if Length(AVoices) = 0 then
  begin
    AError := 'There are no FB-01 voices to write';
    Exit;
  end;
  AStream.Size := 0;
  AStream.Position := 0;
  for I := 0 to High(AVoices) do
    if AStream.Write(AVoices[I].Data, FB01_VOICE_SIZE) <> FB01_VOICE_SIZE then
    begin
      AError := Format('Unable to write raw voice record %d', [I]);
      Exit;
    end;
  Result := True;
end;

function FB01LoadRaw(const AFileName: string; out AVoices: TFB01VoiceArray;
  out AError: string): Boolean;
var
  S: TFileStream;
begin
  Result := False;
  AError := '';
  if not FileExists(AFileName) then
  begin
    AError := 'File not found: ' + AFileName;
    Exit;
  end;
  S := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    Result := FB01ReadRawStream(S, AVoices, AError);
  finally
    S.Free;
  end;
end;

function FB01SaveRaw(const AFileName: string; const AVoices: TFB01VoiceArray;
  out AError: string): Boolean;
var
  S: TFileStream;
begin
  Result := False;
  AError := '';
  if Length(AVoices) = 0 then
  begin
    AError := 'There are no FB-01 voices to write';
    Exit;
  end;
  S := TFileStream.Create(AFileName, fmCreate);
  try
    Result := FB01WriteRawStream(S, AVoices, AError);
  finally
    S.Free;
  end;
end;

end.
