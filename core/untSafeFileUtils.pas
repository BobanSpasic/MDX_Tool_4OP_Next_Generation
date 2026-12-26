unit untSafeFileUtils;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils, Masks;

function SameByteArrays(const A1, A2: array of Byte): Boolean;
function PosBytes(const ABytes: array of Byte; AStream: TStream;
  AFromPos: Int64 = 0): Int64;
function SafeFileName(const AName: string; AMaxLength: SizeInt = 180): string;
procedure FindFilesRecursive(const ADirectory, AMask: string; AFiles: TStrings);

implementation

function SameByteArrays(const A1, A2: array of Byte): Boolean;
var I: SizeInt;
begin
  Result := False;
  if Length(A1) <> Length(A2) then Exit;
  for I := 0 to High(A1) do
    if A1[I] <> A2[I] then Exit;
  Result := True;
end;

function PosBytes(const ABytes: array of Byte; AStream: TStream;
  AFromPos: Int64): Int64;
var
  StartPos: Int64;
  I: SizeInt;
  B: Byte;
  Match: Boolean;
begin
  Result := -1;
  if (Length(ABytes) = 0) or (AFromPos < 0) then Exit;
  if Int64(Length(ABytes)) > AStream.Size then Exit;
  if AFromPos > AStream.Size - Length(ABytes) then Exit;

  StartPos := AFromPos;
  while StartPos <= AStream.Size - Length(ABytes) do
  begin
    AStream.Position := StartPos;
    Match := True;
    for I := 0 to High(ABytes) do
    begin
      if AStream.Read(B, 1) <> 1 then begin Match := False; Break; end;
      if B <> ABytes[I] then begin Match := False; Break; end;
    end;
    if Match then Exit(StartPos);
    Inc(StartPos);
  end;
end;

function SafeFileName(const AName: string; AMaxLength: SizeInt): string;
const
  InvalidChars: set of AnsiChar = ['<', '>', ':', '"', '/', '\', '|', '?', '*'];
var
  I: SizeInt;
  BaseName, Ext: string;
  Reserved: string;
begin
  BaseName := ExtractFileName(AName);
  Ext := ExtractFileExt(BaseName);
  BaseName := ChangeFileExt(BaseName, '');
  for I := 1 to Length(BaseName) do
    if (BaseName[I] < #32) or (BaseName[I] in InvalidChars) then BaseName[I] := '_';
  for I := 1 to Length(Ext) do
    if (Ext[I] < #32) or (Ext[I] in InvalidChars) then Ext[I] := '_';
  BaseName := Trim(BaseName);
  while (BaseName <> '') and (BaseName[Length(BaseName)] = '.') do
    Delete(BaseName, Length(BaseName), 1);
  if BaseName = '' then BaseName := 'unnamed';
  Reserved := UpperCase(BaseName);
  if (Reserved = 'CON') or (Reserved = 'PRN') or (Reserved = 'AUX') or
     (Reserved = 'NUL') or (Reserved = 'COM1') or (Reserved = 'COM2') or
     (Reserved = 'COM3') or (Reserved = 'COM4') or (Reserved = 'COM5') or
     (Reserved = 'COM6') or (Reserved = 'COM7') or (Reserved = 'COM8') or
     (Reserved = 'COM9') or (Reserved = 'LPT1') or (Reserved = 'LPT2') or
     (Reserved = 'LPT3') or (Reserved = 'LPT4') or (Reserved = 'LPT5') or
     (Reserved = 'LPT6') or (Reserved = 'LPT7') or (Reserved = 'LPT8') or
     (Reserved = 'LPT9') then BaseName := '_' + BaseName;
  Result := BaseName + Ext;
  while (Result <> '') and ((Result[Length(Result)] = '.') or
    (Result[Length(Result)] = ' ')) do
    Delete(Result, Length(Result), 1);
  if AMaxLength > 0 then
  begin
    if Length(Result) > AMaxLength then
      Result := Copy(Result, 1, AMaxLength);
    while (Result <> '') and ((Result[Length(Result)] = '.') or
      (Result[Length(Result)] = ' ')) do
      Delete(Result, Length(Result), 1);
  end;
  if Result = '' then Result := 'unnamed';
end;

procedure FindFilesRecursive(const ADirectory, AMask: string; AFiles: TStrings);
var
  SR: TSearchRec;
  DirName, FullName: string;
  SearchResult: Integer;
begin
  DirName := IncludeTrailingPathDelimiter(ADirectory);
  SearchResult := FindFirst(DirName + '*', faAnyFile, SR);
  if SearchResult <> 0 then Exit;
  try
    repeat
      if (SR.Name <> '.') and (SR.Name <> '..') then
      begin
        FullName := DirName + SR.Name;
        if (SR.Attr and faDirectory) <> 0 then
          FindFilesRecursive(FullName, AMask, AFiles)
        else if MatchesMask(SR.Name, AMask) then
          AFiles.Add(FullName);
      end;
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
end;

end.
