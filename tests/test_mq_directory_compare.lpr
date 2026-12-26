program test_mq_directory_compare;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untMQDirectoryCompare;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then raise Exception.Create('FAIL: ' + AMessage);
end;

procedure Put(const AName, AData: string);
var S: TFileStream;
begin
  ForceDirectories(ExtractFileDir(AName));
  S := TFileStream.Create(AName, fmCreate);
  try
    if Length(AData) > 0 then S.WriteBuffer(AData[1], Length(AData));
  finally
    S.Free;
  end;
end;

var
  Root, LeftDir, RightDir: string;
  Report: TStringList;
begin
  Root := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'mq_directory_compare_test';
  LeftDir := IncludeTrailingPathDelimiter(Root) + 'left';
  RightDir := IncludeTrailingPathDelimiter(Root) + 'right';
  ForceDirectories(LeftDir);
  ForceDirectories(RightDir);
  Report := TStringList.Create;
  try
    Put(LeftDir + PathDelim + 'same.bin', #1#2);
    Put(LeftDir + PathDelim + 'changed-size.bin', #1#2#3);
    Put(LeftDir + PathDelim + 'rename-old.bin', #8#8);
    Put(LeftDir + PathDelim + 'left-only.bin', #9);
    Put(LeftDir + PathDelim + 'nested' + PathDelim + 'changed-bytes.bin', #5#6);

    Put(RightDir + PathDelim + 'same.bin', #1#2);
    Put(RightDir + PathDelim + 'changed-size.bin', #1#2#3#4);
    Put(RightDir + PathDelim + 'rename-new.bin', #8#8);
    Put(RightDir + PathDelim + 'right-only.bin', #7);
    Put(RightDir + PathDelim + 'nested' + PathDelim + 'changed-bytes.bin', #5#9);

    CompareDirectories(LeftDir, RightDir, Report);
    Check(Pos('FILE side="LEFT" path="same.bin" size=2 sha256=', Report.Text) > 0,
      'left-side SHA-256 inventory line');
    Check(Pos('FILE side="RIGHT" path="same.bin" size=2 sha256=', Report.Text) > 0,
      'right-side SHA-256 inventory line');
    Check(Pos('SAME_PATH_IDENTICAL name="same.bin"', Report.Text) > 0,
      'identical same-path file');
    Check(Pos('SAME_PATH_SIZE_CHANGED name="changed-size.bin"', Report.Text) > 0,
      'same path with changed size');
    Check(Pos('SAME_PATH_BYTES_CHANGED name="nested/changed-bytes.bin"', Report.Text) > 0,
      'same path and size but changed bytes');
    Check(Pos('IDENTICAL_CONTENT_DIFFERENT_PATH left="rename-old.bin" right="rename-new.bin"', Report.Text) > 0,
      'identical content at a different path');
    Check(Pos('LEFT_ONLY name="left-only.bin"', Report.Text) > 0,
      'left-only file');
    Check(Pos('RIGHT_ONLY name="right-only.bin"', Report.Text) > 0,
      'right-only file');
    Check(Pos('SamePathIdentical=1', Report.Text) > 0, 'same path count');
    Check(Pos('SamePathSizeChanged=1', Report.Text) > 0, 'size change count');
    Check(Pos('SamePathBytesChanged=1', Report.Text) > 0, 'byte change count');
    Check(Pos('IdenticalContentDifferentPath=1', Report.Text) > 0, 'rename count');
    Check(Pos('ComparisonComplete=True', Report.Text) > 0, 'completion marker');
    WriteLn('All generic directory comparison tests passed.');
  finally
    Report.Free;
    DeleteFile(LeftDir + PathDelim + 'same.bin');
    DeleteFile(LeftDir + PathDelim + 'changed-size.bin');
    DeleteFile(LeftDir + PathDelim + 'rename-old.bin');
    DeleteFile(LeftDir + PathDelim + 'left-only.bin');
    DeleteFile(LeftDir + PathDelim + 'nested' + PathDelim + 'changed-bytes.bin');
    DeleteFile(RightDir + PathDelim + 'same.bin');
    DeleteFile(RightDir + PathDelim + 'changed-size.bin');
    DeleteFile(RightDir + PathDelim + 'rename-new.bin');
    DeleteFile(RightDir + PathDelim + 'right-only.bin');
    DeleteFile(RightDir + PathDelim + 'nested' + PathDelim + 'changed-bytes.bin');
    RemoveDir(LeftDir + PathDelim + 'nested');
    RemoveDir(RightDir + PathDelim + 'nested');
    RemoveDir(LeftDir);
    RemoveDir(RightDir);
    RemoveDir(Root);
  end;
end.
