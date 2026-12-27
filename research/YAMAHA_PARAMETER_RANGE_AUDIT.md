# Yamaha 4OP parameter-range audit

**Status: model-specific VCED validation is implemented for DX21, TX81Z and DX11/V2; TX81Z ACED and DX11 ACED/ACED2 validation are also implemented.** V50 uses dedicated tables, with explicitly reserved extension bytes preserved rather than assigned guessed semantic ranges.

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

The V50 manual separately confirms that ACED2 adds parameters to the TX81Z/DX11 generation and ACED3 adds parameters to the DX11 generation for V50. It also states that operator on/off is a temporary editing convenience and cannot be stored in a voice. Source: https://manualzz.com/doc/22289400/yamaha-v50-digital-synthesizer-product-manual

## Implementation

GetVCEDParameterRange in core/untYamaha4OPProfiles.pas provides model-aware ranges for all applicable bulk VCED data bytes for DX21, TX81Z and DX11/V2:
- DX21-specific release-rate, detune, AMS and PEG-rate-1 differences are represented.
- TX81Z PEG parameters 87–92 return “not applicable”; they are not falsely range-checked as active parameters.
- DX11/V2 has active PEG fields and its documented 0–100 BC pitch-bias range.
- The voice name bytes are checked against the documented 32–127 range.
- V50 continues using its existing V50-specific tables and normalization. Explicitly reserved V50 ACED2 byte 9 and ACED3 bytes 8..19 are excluded from semantic range checks and normalization.
- DS-55 DELAY and YS EFEDS data remain preserved; they are not folded into these VCED range profiles.

T4OPVoiceContainer.CheckMinMax now uses these ranges for DX21, TX81Z and DX11/V2. It also validates TX81Z ACED and DX11 ACED/ACED2 fields where the manuals give numeric limits. DX11 ACED2 bytes 4..9 are documented as reserved, so they are preserved but not range-clamped. The V50 ACED2 byte 9 and ACED3 bytes 8..19 are likewise explicitly labelled reserved and are now excluded from semantic validation/clamping.

The packed VMEM decoder preserves raw release-rate values, including zero. This matters because DX21 allows 0..15 while TX81Z/DX11 require 1..15: decoding must not silently normalize an invalid TX81Z value or destroy a valid DX21 value. Model-aware validation reports the correct result.

`T4OPBankContainer.Model` controls packed VMEM interpretation for all 32 voices. The selected model is applied before bank decoding and propagated when retrieving or setting a voice. `T4OPVoiceContainer.InitVoice` resets patch data without discarding the caller-selected model, allowing full SysEx imports to be loaded under the selected profile.

## DX11/V50 packed-field distinction

ACED2 packed-field decoding is model-aware. DX11 ACED2 bytes 4–9 are exposed as reserved rather than decoded as V50 fields. When a DX11 voice is edited and repacked, the corresponding raw bit-6 values in VMEM/AMEM are retained. The model setter re-decodes the existing packed record under the selected model while retaining the original extension bytes. V50 retains its fixed-range-mode/level-sign interpretation. Regression tests cover all eight packed bit locations and the V50 interpretation.

## Important validation layers

- **Transport validity:** frame boundaries, checksum, 7-bit MIDI payload.
- **Structural validity:** message/model ID, record length, bitfield shape and reserved fields.
- **Semantic range validity:** documented model-specific parameter limits.

A file can pass transport and structural checks while some extension semantics remain unsupported.

## V50 Table 1 source and boundary-test coverage

The V50 authorized product manual identifies the relevant voice parameter table as **Table 1**, printed pages 134–135 (manual page sequence 134–135). Its accompanying note distinguishes parameters added or modified relative to TX81Z (%%% markers) and DX11 (### markers). The same manual's SysEx section defines ACED3 as the V50 extension to the DX11 parameter set and documents the bulk-block composition and transmission order.

Source: https://manualzz.com/doc/22289400/yamaha-v50-digital-synthesizer-product-manual (Table 1 and SysEx section; printed pages 134–135).

Important source limitation: the accessible text extraction exposes the Table 1 heading and explanatory note, but not the table cells themselves; the parameter table is rendered as page imagery. Consequently, the current V50 min/max constants are retained as the repository's existing data pending direct visual transcription or an independently readable Yamaha source. The tests added here verify that the validator consistently enforces every semantic minimum/maximum already encoded in those tables; they are regression tests, not independent proof that each constant matches Yamaha's original table.

Boundary tests now exercise every semantic field in V50 VCED indices 0–92, ACED indices 0–22, ACED2 indices 0–8, and ACED3 indices 0–7. For each field, they check one value above the current maximum and, where the minimum is nonzero, one value below the current minimum. Reserved ACED2 index 9 and ACED3 indices 8–19 are deliberately excluded and separately tested for byte preservation.

## Remaining work

1. Confirm DX11 packed reserved-bit behavior against real DX11/V2 bank dumps when available; the code preserves source bits but does not assign undocumented semantics.
2. Resolve the TX81Z ACED fixed-frequency-range ambiguity: the manual's numeric range says 1–7 while its explanatory note identifies value 0 as 250 Hz. Current validation accepts 0–7 pending stronger evidence.
3. Complete V50 range verification against original MIDI parameter tables and expand boundary tests for every semantic field.
4. Add real fixture validation and byte-preserving round-trip tests for each model.

Do not use TX7 PCED or MDX PCEDx performance tables as voice parameter range tables.
