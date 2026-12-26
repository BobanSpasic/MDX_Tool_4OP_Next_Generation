unit untSQZArchive;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

procedure ListSQZArchive(const AFileName: string; ADest: TStrings);
procedure ExtractSQZArchive(const AFileName, AOutputDir: string);

implementation

uses ZStream, untBinaryUtils;

function ReadExact(AStream: TStream; var ABuffer; ACount: LongInt): Boolean;
begin
  Result := (ACount >= 0) and (AStream.Read(ABuffer, ACount) = ACount);
end;

function ReadLE32(AStream: TStream; out AValue: LongWord): Boolean;
var
  B: array[0..3] of Byte;
begin
  AValue := 0;
  Result := ReadExact(AStream, B, SizeOf(B));
  if Result then
    AValue := LongWord(B[0]) or (LongWord(B[1]) shl 8) or
      (LongWord(B[2]) shl 16) or (LongWord(B[3]) shl 24);
end;

function SafeMemberPath(const AName: string; out ARelativePath: string): Boolean;
var
  S, Part: string;
  P: SizeInt;
begin
  Result := False;
  ARelativePath := '';
  if (AName = '') or (Pos(#0, AName) > 0) then Exit;
  S := StringReplace(AName, #92, '/', [rfReplaceAll]);
  if (S = '') or (S[1] = '/') or (Pos(':', S) > 0) then Exit;
  while S <> '' do
  begin
    P := Pos('/', S);
    if P = 0 then
    begin
      Part := S;
      S := '';
    end
    else
    begin
      Part := Copy(S, 1, P - 1);
      Delete(S, 1, P);
    end;
    if (Part = '..') or (Part = '.') or (Part = '') then Exit;
  end;
  ARelativePath := StringReplace(AName, #92, PathDelim, [rfReplaceAll]);
  Result := True;
end;

procedure ReadSQZHeader(AStream: TStream; out ACount: LongWord);
var
  Magic: array[0..3] of AnsiChar;
begin
  AStream.Position := 0;
  if not ReadExact(AStream, Magic, SizeOf(Magic)) then
    raise Exception.Create('Truncated SQZ header');
  if (Magic[0] <> 'S') or (Magic[1] <> 'Q') or
     (Magic[2] <> 'Z') or (Magic[3] <> ' ') then
    raise Exception.Create('Not a recognized SQZ module (missing "SQZ " signature)');
  if not ReadLE32(AStream, ACount) then
    raise Exception.Create('Truncated SQZ member count');
  if (ACount = 0) or (ACount > 100000) then
    raise Exception.CreateFmt('Implausible SQZ member count: %d', [ACount]);
end;

procedure ReadMemberHeader(AStream: TStream; out AName: string;
  out ACompressedSize: LongWord);
var
  NameLength: Byte;
  NameBytes: array of AnsiChar;
begin
  AName := '';
  ACompressedSize := 0;
  if not ReadExact(AStream, NameLength, 1) then
    raise Exception.Create('Truncated SQZ member name length');
  if NameLength = 0 then
    raise Exception.Create('Empty SQZ member name');
  SetLength(NameBytes, NameLength);
  if not ReadExact(AStream, NameBytes[0], NameLength) then
    raise Exception.Create('Truncated SQZ member name');
  SetString(AName, PAnsiChar(@NameBytes[0]), NameLength);
  if not ReadLE32(AStream, ACompressedSize) then
    raise Exception.Create('Truncated SQZ compressed-size field');
  if ACompressedSize < 18 then
    raise Exception.CreateFmt('Invalid gzip member size for %s', [AName]);
  if not IsRangeValid(AStream.Position, ACompressedSize, AStream.Size) then
    raise Exception.CreateFmt('SQZ member %s exceeds archive boundary', [AName]);
end;

procedure ListSQZArchive(const AFileName: string; ADest: TStrings);
var
  S: TFileStream;
  Count, I, CompressedSize: LongWord;
  Name: string;
begin
  if not FileExists(AFileName) then
    raise Exception.Create('SQZ archive not found: ' + AFileName);
  S := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  try
    ReadSQZHeader(S, Count);
    ADest.Clear;
    ADest.Add('SQZ members=' + IntToStr(Count));
    for I := 0 to Count - 1 do
    begin
      ReadMemberHeader(S, Name, CompressedSize);
      ADest.Add(Format('%4.4d  %s  gzip_size=%d  data_offset=%d',
        [I, Name, CompressedSize, S.Position]));
      S.Position := S.Position + CompressedSize;
    end;
    if S.Position <> S.Size then
      ADest.Add(Format('WARNING trailing_bytes=%d', [S.Size - S.Position]));
  finally
    S.Free;
  end;
end;

procedure ExtractSQZArchive(const AFileName, AOutputDir: string);
var
  S: TFileStream;
  GzipFile: TFileStream;
  GzipInput: TGZFileStream;
  Output: TFileStream;
  Count, I, CompressedSize: LongWord;
  Name, RelativeName, TempName, TargetName: string;
  Seen: TStringList;
  Buffer: array[0..8191] of Byte;
  N: LongInt;
begin
  if not FileExists(AFileName) then
    raise Exception.Create('SQZ archive not found: ' + AFileName);
  S := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  Seen := TStringList.Create;
  try
    Seen.Sorted := True;
    Seen.Duplicates := dupError;
    ReadSQZHeader(S, Count);
    ForceDirectories(AOutputDir);
    for I := 0 to Count - 1 do
    begin
      ReadMemberHeader(S, Name, CompressedSize);
      if not SafeMemberPath(Name, RelativeName) then
        raise Exception.CreateFmt('Unsafe SQZ member path rejected: %s', [Name]);
      if Seen.IndexOf(RelativeName) >= 0 then
        raise Exception.CreateFmt('Duplicate SQZ member path rejected: %s',
          [Name]);
      Seen.Add(RelativeName);
      TargetName := IncludeTrailingPathDelimiter(AOutputDir) + RelativeName;
      ForceDirectories(ExtractFileDir(TargetName));

      TempName := GetTempFileName(GetTempDir(False), 'sqz');
      try
        GzipFile := TFileStream.Create(TempName, fmCreate);
        try
          GzipFile.CopyFrom(S, CompressedSize);
        finally
          GzipFile.Free;
        end;

        GzipInput := TGZFileStream.Create(TempName, gzOpenRead);
        try
          Output := TFileStream.Create(TargetName, fmCreate);
          try
            repeat
              N := GzipInput.Read(Buffer, SizeOf(Buffer));
              if N > 0 then Output.WriteBuffer(Buffer, N);
            until N = 0;
          finally
            Output.Free;
          end;
        finally
          GzipInput.Free;
        end;
      finally
        DeleteFile(TempName);
      end;
    end;
    if S.Position <> S.Size then
      raise Exception.CreateFmt('SQZ archive has %d unexpected trailing byte(s)',
        [S.Size - S.Position]);
  finally
    Seen.Free;
    S.Free;
  end;
end;

end.
