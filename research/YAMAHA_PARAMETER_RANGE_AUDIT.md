# Yamaha 4OP parameter-range audit

**Status: partial; no new TX81Z, DX11 or DX21 clamp tables are authorized by this audit.**

## Findings from the current implementation

- `T4OP_VCED_Dump` is the 94-byte unpacked voice-edit representation. The shared record layout contains fields whose meaning/range differs by model. It is not itself a model-specific validation profile.
- `V50_VCED_MIN_MAX_INT`, `V50_ACED_MIN_MAX_INT`, `V50_ACED2_MIN_MAX_INT` and `V50_ACED3_MIN_MAX_INT` are the only model-labelled voice/extension range tables currently used by `T4OPVoiceContainer.CheckMinMax` and `Normalize`.
- The V50 VCED table has 94 entries, while the current validator deliberately checks indices 0..92. Index 93 is the operator-on/off parameter-change byte and must not be treated as an ordinary stored voice parameter. Preserve this distinction.
- `TX7_PCED_MIN_MAX_INT` is a TX7 performance table; `MDX_PCEDx_MIN_MAX_INT` is a performance/part table. Neither is a TX81Z/DX11/DX21 voice-parameter range table. Reusing either for voice validation would be a category error.
- The packed VMEM representation stores several logical values in bit fields. Validate those bit fields against their documented widths and semantics; do not apply unpacked VCED ranges directly to packed bytes.
- Comments in record declarations and legacy constants are useful leads, not sufficient provenance for a new model-specific clamp profile.

## Current safe behavior

| Model / data | Safe validation today | Range normalization |
|---|---|---|
| DX21 | SysEx framing, checksum, 7-bit payload, known record geometry | Not implemented |
| TX81Z | Same structural checks; preserve ACED and other source extensions | Not implemented |
| DX11 / V2 | Same structural checks; preserve ACED2 and PEG data | Not implemented |
| V50 | Structural checks plus existing V50 VCED/ACED/ACED2/ACED3 table checks | Existing V50-only normalization |
| DS-55 DELAY / YS EFEDS | Preserve source blocks and validate framing/7-bit transport | No cross-model normalization |

For non-V50 models, `CheckMinMax` explicitly refuses to apply V50 ranges. Keep that guard. Do not silently return success or clamp to guessed values.

## Documentary evidence already available

The TX81Z owner's manual documents compatibility with DX21/DX27/DX100 and explicitly describes semantic differences: waveform selection and fixed-frequency/fine-frequency features are TX81Z additions; release-rate handling differs; EG shift, pitch EG and chorus are not equivalent across the models; pitch-bias behavior differs. These facts justify conversion warnings and model-aware mapping, but do not provide a complete parameter-range table for every target.

The DX11 service manual is already cited in the model-identification research for PEG and transmission structures. It must be consulted parameter-by-parameter before any DX11-specific range is committed. DX21/DX27/DX100 service/owner manuals likewise need to be used for the older family. DX11 and V2 remain aliases for one model.

## Required evidence before adding a range profile

For every parameter, record:
1. model and exact data structure (VCED, ACED, packed VMEM, performance, effect, etc.);
2. parameter name and byte/bit offset;
3. legal minimum and maximum, including signed/encoded interpretation;
4. initial/default value only when explicitly documented;
5. source manual title, revision, page and a short supporting excerpt or captured table;
6. whether out-of-range values are rejected, masked, clamped by the instrument, or reserved;
7. at least one real SysEx fixture where possible.

Keep three validation layers distinct:
- **Transport validity:** frame boundaries, checksum, 7-bit MIDI payload.
- **Structural validity:** message/model ID, record length, bitfield shape and reserved fields.
- **Semantic range validity:** documented model-specific parameter limits.

A file can pass the first two layers while its semantic parameter ranges remain unknown. Report that state explicitly rather than labelling the file invalid.

## Next validation tasks

- Extract exact VCED/VMEM parameter tables from the TX81Z and DX21 service/owner manuals and compare the mappings against the existing Pascal record offsets.
- Extract DX11-specific VCED, ACED/ACED2 and PEG ranges from the DX11 service manual; verify V2 alias handling without creating a second profile.
- Audit V50 table provenance and the index-93 operator-switch exclusion against the V50 documentation.
- Add table-driven boundary tests only after the source evidence is recorded.
- Add round-trip tests that prove validation does not rewrite untouched source bytes.

## Sources

- Yamaha TX81Z owner's manual, compatibility section: https://www.polynominal.com/site/studio/gear/sold/yamaha_tx81Z/yamaha-tx81z-manual.pdf#page=48
- Yamaha TX81Z manual, SysEx data format: https://www.thesnowfields.com/manuals/Yamaha%20TX81Z.pdf#page=69
- Yamaha DX11 service manual: https://analogpolyphonic.com/public/files/yamaha-dx11-service-manual.pdf
- Yamaha TX81Z service manual: https://mgregory22.me/tx81z/files/Yamaha_TX81Z_ServiceManual.pdf
