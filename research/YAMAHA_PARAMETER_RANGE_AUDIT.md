# Yamaha 4OP parameter-range audit

**Status: initial model-specific VCED validation is implemented for DX21, TX81Z and DX11/V2; V50 retains its existing dedicated tables.** ACED/ACED2 semantic validation for TX81Z and DX11 remains a follow-up.

## Primary-source evidence

### DX21

The Yamaha DX21 owner's manual, section 5-2, gives the VCED ranges. It explicitly documents:
- Release rate: 0–15 (unlike TX81Z and DX11, which use 1–15).
- Detune: 0–7 (unlike TX81Z and DX11, which use 0–6).
- Pitch EG rate 1: 10–99; remaining PEG rates and levels: 0–99.
- AMS: 0–7.

Sources:
- Owner's manual, section 5-2: https://homepages.abdn.ac.uk/d.j.benson/pages/dx7/manuals/dx21-man.pdf#page=48
- DX21 service manual, voice parameter table: https://www.polynominal.com/yamaha-dx21/yamaha-dx21-service-manual.pdf#page=16

### TX81Z

The Yamaha TX81Z owner's manual, System Exclusive Data Format, pages 71–72, documents:
- Common VCED operator ranges: AR/D1R/D2R 0–31; RR 1–15; D1L 0–15; LS 0–99; RS 0–3; EBS 0–7; AME 0–1; KVS 0–7; output 0–99; frequency 0–63; detune 0–6.
- Common voice parameters 52–76 and name characters 77–86.
- Parameters 87–92 are explicitly unused on TX81Z.
- ACED extension parameters and their documented values.

Source: https://www.thesnowfields.com/manuals/Yamaha%20TX81Z.pdf#page=71

### DX11 / V2

The Yamaha DX11 service manual, Table 1-1, pages 47–48, documents:
- VCED is 93 bytes (parameters 0–92); parameter 93 is an operator on/off parameter-change-only field, not part of the 93-byte bulk VCED.
- Operator ranges: AR/D1R/D2R 0–31; RR 1–15; D1L 0–15; LS 0–99; RS 0–3; EBS 0–7; AME 0–1; KVS 0–7; OUT 0–99; CRS 0–63; DET 0–6.
- Common parameters 52–76; BC pitch bias is 0–100.
- Voice name bytes are 32–127.
- PEG parameters 87–92 are 0–99.
- ACED and ACED2 ranges are documented in the same table.

Source: https://analogpolyphonic.com/public/files/yamaha-dx11-service-manual.pdf#page=41

## Implementation

GetVCEDParameterRange in core/untYamaha4OPProfiles.pas now provides model-aware ranges for all 93 bulk VCED data bytes for DX21, TX81Z and DX11/V2:
- DX21-specific release-rate, detune, AMS and PEG-rate-1 differences are represented.
- TX81Z PEG parameters 87–92 return “not applicable”; they are not falsely range-checked as active parameters.
- DX11/V2 has active PEG fields and its documented 0–100 BC pitch-bias range.
- The voice name bytes are checked against the documented 32–127 range.
- V50 continues using its existing V50-specific tables and normalization.
- DS-55 DELAY and YS EFEDS data remain preserved; they are not folded into these VCED range profiles.

T4OPVoiceContainer.CheckMinMax now uses these ranges for DX21, TX81Z and DX11/V2. It does not apply V50 tables to those models. The new tests cover boundary distinctions and model-specific rejection/acceptance.

## Important validation layers

- **Transport validity:** frame boundaries, checksum, 7-bit MIDI payload.
- **Structural validity:** message/model ID, record length, bitfield shape and reserved fields.
- **Semantic range validity:** documented model-specific parameter limits.

A file can pass transport and structural checks while some extension semantics remain unsupported.

## Remaining work

1. Implement and test TX81Z ACED parameter limits, including its model-specific fixed-frequency-range minimum.
2. Implement DX11 ACED and ACED2 semantic validation from Table 1-1.
3. Audit V50 range-table provenance against the V50 manual and test all table boundaries.
4. Check model-specific packed VMEM bitfields separately from unpacked VCED bytes.
5. Add real fixture validation and byte-preserving round-trip tests for each model.

Do not use TX7 PCED or MDX PCEDx performance tables as voice parameter range tables.
