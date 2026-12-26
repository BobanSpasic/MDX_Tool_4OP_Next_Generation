program test_mq_instrument_ini_compare;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untMQInstrumentINICompare;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then raise Exception.Create('FAIL: ' + AMessage);
end;

procedure PutText(const AFileName, AText: string);
var
  S: TStringList;
begin
  ForceDirectories(ExtractFileDir(AFileName));
  S := TStringList.Create;
  try
    S.Text := AText;
    S.SaveToFile(AFileName);
  finally
    S.Free;
  end;
end;

procedure PutByte(const AFileName: string);
var
  S: TFileStream;
  B: Byte;
begin
  ForceDirectories(ExtractFileDir(AFileName));
  B := 1;
  S := TFileStream.Create(AFileName, fmCreate);
  try
    S.WriteBuffer(B, 1);
  finally
    S.Free;
  end;
end;

var
  Root, AlphaINI, BetaINI: string;
  Files: array[0..1] of string;
  Report: TStringList;
begin
  Root := IncludeTrailingPathDelimiter(GetTempDir(False)) +
    'mq_ini_compare_test';
  AlphaINI := Root + PathDelim + 'Alpha.ini';
  BetaINI := Root + PathDelim + 'Beta.ini';
  ForceDirectories(Root + PathDelim + 'resources');
  PutByte(Root + PathDelim + 'resources' + PathDelim + 'ONE.BNK');
  PutByte(Root + PathDelim + 'resources' + PathDelim + 'TWO.BNK');
  PutText(AlphaINI,
    '[Instrument]' + LineEnding +
    'Name=Alpha' + LineEnding +
    'Dir=resources' + LineEnding +
    'NumDrivers=2' + LineEnding +
    'ID0=ONE.BNK' + LineEnding +
    'ID1=TWO.BNK' + LineEnding +
    'Ins0=1' + LineEnding +
    'Ins1=0' + LineEnding +
    'Auto0=1' + LineEnding +
    'Auto1=0' + LineEnding +
    'FreeMem=5' + LineEnding);
  PutText(BetaINI,
    '[Instrument]' + LineEnding +
    'Name=Beta' + LineEnding +
    'Dir=resources' + LineEnding +
    'NumDrivers=3' + LineEnding +
    'ID0=ONE.BNK' + LineEnding +
    'ID1=OLD.BNK' + LineEnding +
    'ID1=TWO.BNK' + LineEnding +
    'Ins0=1' + LineEnding +
    'Ins1=1' + LineEnding +
    'Auto0=1' + LineEnding +
    'Auto1=0' + LineEnding +
    'FreeMem=8' + LineEnding);
  Files[0] := AlphaINI;
  Files[1] := BetaINI;
  Report := TStringList.Create;
  try
    CompareMQInstrumentINIFiles(Files, Report);
    Check(Pos('Format=MQInstrumentINIComparison', Report.Text) > 0,
      'format marker');
    Check(Pos('SETTING key="FreeMem" m0="5" m1="8"', Report.Text) > 0,
      'configuration value difference');
    Check(Pos('DUPLICATE_KEY model="Beta" detail="ID1 previous=OLD.BNK current=TWO.BNK line=8"', Report.Text) > 0,
      'duplicate source key is reported');
    Check(Pos('DRIVER model="Beta" slot=1 id="TWO.BNK"', Report.Text) > 0,
      'effective duplicate key value');
    Check(Pos('DRIVER model="Beta" slot=2 id="<absent>"', Report.Text) > 0,
      'missing driver slot');
    Check(Pos('MODEL_COUNTS model="Beta" missing_id_slots=1', Report.Text) > 0,
      'missing slot summary');
    Check(Pos('resource="ONE.BNK"', Report.Text) > 0,
      'resource existence check');
    Check(Pos('ComparisonComplete=True', Report.Text) > 0,
      'completion marker');
    WriteLn('All instrument INI comparison tests passed.');
  finally
    Report.Free;
    DeleteFile(Root + PathDelim + 'resources' + PathDelim + 'ONE.BNK');
    DeleteFile(Root + PathDelim + 'resources' + PathDelim + 'TWO.BNK');
    DeleteFile(AlphaINI);
    DeleteFile(BetaINI);
    RemoveDir(Root + PathDelim + 'resources');
    RemoveDir(Root);
  end;
end.
