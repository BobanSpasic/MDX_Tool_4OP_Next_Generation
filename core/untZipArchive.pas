unit untZipArchive;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

procedure ListZipArchive(const AFileName: string; ADest: TStrings);
procedure ExtractZipArchive(const AFileName, AOutputDir: string);

implementation

uses Zipper;

function IsSafeArchivePath(const AName: string): Boolean;
var
  S, Part: string;
  P: SizeInt;
begin
  Result := False;
  if (AName = '') or (Pos(#0, AName) > 0) then Exit;
  S := StringReplace(AName, '\\', '/', [rfReplaceAll]);
  if (S[1] = '/') or (Pos(':', S) > 0) then Exit;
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
    if (Part = '..') or (Part = '.') then Exit;
  end;
  Result := True;
end;

procedure ListZipArchive(const AFileName: string; ADest: TStrings);
var
  Z: TUnZipper;
  I: Integer;
  E: TFullZipFileEntry;
begin
  if not FileExists(AFileName) then
    raise Exception.Create('ZIP archive not found: ' + AFileName);
  Z := TUnZipper.Create;
  try
    Z.FileName := AFileName;
    Z.Examine;
    ADest.Clear;
    ADest.Add('ZIP entries=' + IntToStr(Z.Entries.Count));
    for I := 0 to Z.Entries.Count - 1 do
    begin
      E := Z.Entries[I];
      ADest.Add(Format('%4.4d  %s  size=%d  compressed=%d  method=%d  crc32=%s',
        [I, E.ArchiveFileName, E.Size, E.CompressedSize,
         E.CompressMethod, IntToHex(E.CRC32, 8)]));
    end;
  finally
    Z.Free;
  end;
end;

procedure ExtractZipArchive(const AFileName, AOutputDir: string);
var
  Z: TUnZipper;
  I: Integer;
  E: TFullZipFileEntry;
begin
  if not FileExists(AFileName) then
    raise Exception.Create('ZIP archive not found: ' + AFileName);
  Z := TUnZipper.Create;
  try
    Z.FileName := AFileName;
    Z.Examine;
    for I := 0 to Z.Entries.Count - 1 do
    begin
      E := Z.Entries[I];
      if not IsSafeArchivePath(E.ArchiveFileName) then
        raise Exception.CreateFmt('Unsafe ZIP entry path rejected: %s',
          [E.ArchiveFileName]);
      if E.IsLink then
        raise Exception.CreateFmt('ZIP symbolic link rejected: %s',
          [E.ArchiveFileName]);
    end;
    ForceDirectories(AOutputDir);
    Z.OutputPath := IncludeTrailingPathDelimiter(AOutputDir);
    Z.UnZipAllFiles;
  finally
    Z.Free;
  end;
end;

end.
