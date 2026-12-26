program test_smf;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, untSMFScanner;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then raise Exception.Create('FAIL: ' + AMessage);
end;

const
  SMF: array[0..31] of Byte = (
    $4D,$54,$68,$64, $00,$00,$00,$06, $00,$00,$00,$01,$00,$60,
    $4D,$54,$72,$6B, $00,$00,$00,$0A,
    $00,$F0,$03,$43,$00,$F7, $00,$FF,$2F,$00
  );

var
  S: TMemoryStream;
  Info: TSMFInfo;
  Events: TSMFSysExEvents;
begin
  S := TMemoryStream.Create;
  try
    S.WriteBuffer(SMF, SizeOf(SMF));
    ScanStandardMIDI(S, Info, Events);
    Check(Info.IsStandardMIDI, 'SMF header recognized');
    Check(Info.FormatType = 0, 'SMF format 0');
    Check(Info.TrackCount = 1, 'one MIDI track');
    Check(Info.Division = 96, 'time division');
    Check(Length(Events) = 1, 'one embedded SysEx event');
    Check(Events[0].TrackIndex = 1, 'track number');
    Check(Events[0].StatusByte = $F0, 'SysEx event status');
    Check(Events[0].DataLength = 3, 'SysEx event payload length');
    Check(Events[0].Terminated, 'SysEx event terminator retained');
    Check(Events[0].SevenBitData, 'SysEx event data is 7-bit clean');
    WriteLn('All SMF scanner tests passed.');
  finally
    S.Free;
  end;
end.
