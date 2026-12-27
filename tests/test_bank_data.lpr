program test_bank_data;

{$mode ObjFPC}{$H+}

uses Classes, SysUtils, unt4OPBank, unt4OPVoice, untYamaha4OPSysEx, untYamaha4OPProfiles;

procedure Check(ACondition: Boolean; const AMessage: string);
begin
  if not ACondition then raise Exception.Create('FAIL: ' + AMessage);
end;

var
  Bank, Reloaded: T4OPBankContainer;
  Voice: T4OPVoiceContainer;
  P: T4OP_V50_VCED_Params;
  PackedParams: T4OP_V50_VMEM_Params;
  Input, Output, RoundTrip: TMemoryStream;
  Dumps: TYamaha4OPDumps;
  OriginalBytes, RoundTripBytes: array of Byte;
  I: Integer;
  B: Byte;
begin
  Bank := T4OPBankContainer.Create;
  Reloaded := T4OPBankContainer.Create;
  Input := TMemoryStream.Create;
  Output := TMemoryStream.Create;
  RoundTrip := TMemoryStream.Create;
  Voice := T4OPVoiceContainer.Create;
  try
    for I := 1 to 4096 do Input.WriteByte(0);
    Input.Position := 0;
    Check(Bank.TryLoadBankFromStream(Input, 0), 'exact 4096-byte bank loads');
    Check(not Bank.TryLoadBankFromStream(Input, 1), 'short trailing bank rejected');
    Input.Position := 0;
    Input.WriteByte($80);
    Input.Position := 0;
    Check(not Bank.TryLoadBankFromStream(Input, 0), 'non-7-bit raw VMEM byte rejected');

    // The bank's selected model must be applied before packed VMEM decoding.
    // Exercise DX11-reserved bits in one voice, then edit an unrelated field.
    Input.Clear;
    for I := 1 to 4096 do Input.WriteByte(0);
    Input.Position := 9;  Input.WriteByte($40);
    Input.Position := 19; Input.WriteByte($40);
    Input.Position := 29; Input.WriteByte($40);
    Input.Position := 39; Input.WriteByte($40);
    Input.Position := 73; Input.WriteByte($40);
    Input.Position := 75; Input.WriteByte($40);
    Input.Position := 77; Input.WriteByte($40);
    Input.Position := 79; Input.WriteByte($40);
    Input.Position := 0;
    Bank.Model := ymDX11;
    Check(Bank.TryLoadBankFromStream(Input, 0), 'DX11 bank loads with DX11 decoding');
    Voice.InitVoice;
    Check(Bank.GetVoice(1, Voice), 'retrieve voice from model-aware bank');
    Check(Voice.Model = ymDX11, 'retrieved voice inherits bank model');
    P := Voice.Get_VCED_Params;
    Check((P.ACED2.OP4_Fix_Range_Mode = 0) and
      (P.ACED2.OP3_Fix_Range_Mode = 0) and
      (P.ACED2.OP2_Fix_Range_Mode = 0) and
      (P.ACED2.OP1_Fix_Range_Mode = 0) and (P.ACED2.LS_Sign = 0),
      'DX11 bank does not expose V50-only packed fields');
    P.VCED.params[77] := Ord('X');
    Check(Voice.Set_VCED_Params(P), 'edit unrelated DX11 bank voice parameter');
    PackedParams := Voice.Get_VMEM_Params;
    Check(((PackedParams.VMEM.params[9] and $40) <> 0) and
      ((PackedParams.VMEM.params[19] and $40) <> 0) and
      ((PackedParams.VMEM.params[29] and $40) <> 0) and
      ((PackedParams.VMEM.params[39] and $40) <> 0) and
      ((PackedParams.AMEM.params[0] and $40) <> 0) and
      ((PackedParams.AMEM.params[2] and $40) <> 0) and
      ((PackedParams.AMEM.params[4] and $40) <> 0) and
      ((PackedParams.AMEM.params[6] and $40) <> 0),
      'DX11 bank voice edits preserve reserved packed bits');
    Bank.Model := ymV50;
    Input.Clear;
    for I := 1 to 4096 do Input.WriteByte(0);
    Input.Position := 0;
    Check(Bank.TryLoadBankFromStream(Input, 0),
      'restore zero-valued bank for checksum baseline');

    Bank.SysExBankToStream(16, Output);
    Check(Output.Size = 4104, 'bulk VMEM SysEx size');
    Output.Position := 0;
    Check(Output.ReadByte = $F0, 'SysEx start');
    Check(Output.ReadByte = $43, 'Yamaha manufacturer ID');
    Check(Output.ReadByte = $0F, 'MIDI channel 16 encoded as zero-based channel');
    Check(Output.ReadByte = $04, '4OP bulk dump format');
    Check(Output.ReadByte = $20, 'bulk size MSB');
    Check(Output.ReadByte = $00, 'bulk size LSB');
    Output.Position := Output.Size - 2;
    B := Output.ReadByte;
    Check(B = 0, 'zero-data bank checksum');
    Check(Output.ReadByte = $F7, 'SysEx end');
    ScanYamaha4OP(Output, Dumps, True);
    Check((Length(Dumps) = 1) and (Dumps[0].Kind = ydkVMEM) and
      (Dumps[0].Status = ypsValid), 'serialized bank is a valid Yamaha VMEM dump');
    Check(Reloaded.TryLoadBankFromStream(Output, 6), 'serialized bank reloads from payload offset');

    // Re-emit the reloaded bank and compare the complete SysEx frame, not
    // merely the decoded voice fields. This covers header, all 4096 packed
    // bytes, checksum and terminator in one byte-exact round trip.
    Reloaded.SysExBankToStream(16, RoundTrip);
    Check(RoundTrip.Size = Output.Size, 'bank SysEx round-trip preserves complete frame length');
    SetLength(OriginalBytes, Output.Size);
    SetLength(RoundTripBytes, RoundTrip.Size);
    Output.Position := 0;
    RoundTrip.Position := 0;
    Output.ReadBuffer(OriginalBytes[0], Length(OriginalBytes));
    RoundTrip.ReadBuffer(RoundTripBytes[0], Length(RoundTripBytes));
    for I := 0 to High(OriginalBytes) do
      Check(OriginalBytes[I] = RoundTripBytes[I],
        Format('bank SysEx byte-exact round trip at offset %d', [I]));

    WriteLn('All Yamaha bank tests passed.');
  finally
    Voice.Free;
    RoundTrip.Free;
    Output.Free;
    Input.Free;
    Reloaded.Free;
    Bank.Free;
  end;
end.
