unit untSysExScanner;

{$mode ObjFPC}{$H+}

interface

uses Classes, SysUtils;

type
  TSysExFrame = record
    Offset: Int64;
    Length: Int64;
    Terminated: Boolean;
    SevenBitData: Boolean;
  end;
  TSysExFrames = array of TSysExFrame;

procedure ScanSysEx(AStream: TStream; out AFrames: TSysExFrames;
  AIncludeUnterminated: Boolean = False);

implementation

procedure ScanSysEx(AStream: TStream; out AFrames: TSysExFrames;
  AIncludeUnterminated: Boolean);
var
  P, StartPos: Int64;
  B: Byte;
  Frame: TSysExFrame;
  Count: SizeInt;
begin
  SetLength(AFrames, 0);
  Count := 0;
  P := 0;
  while P < AStream.Size do
  begin
    AStream.Position := P;
    if AStream.Read(B, 1) <> 1 then Break;
    if B <> $F0 then begin Inc(P); Continue; end;

    StartPos := P;
    Inc(P);
    Frame.Offset := StartPos;
    Frame.Terminated := False;
    Frame.SevenBitData := True;
    while P < AStream.Size do
    begin
      AStream.Position := P;
      if AStream.Read(B, 1) <> 1 then Break;
      if B = $F7 then
      begin
        Frame.Terminated := True;
        Inc(P);
        Break;
      end;
      if B >= $80 then Frame.SevenBitData := False;
      Inc(P);
    end;
    Frame.Length := P - StartPos;
    if Frame.Terminated or AIncludeUnterminated then
    begin
      SetLength(AFrames, Count + 1);
      AFrames[Count] := Frame;
      Inc(Count);
    end;
    if not Frame.Terminated then Break;
  end;
end;

end.
