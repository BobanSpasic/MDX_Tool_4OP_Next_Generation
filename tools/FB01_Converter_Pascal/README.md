# Native Free Pascal FB-01 converter

This is a separate Free Pascal converter application/library. It is intentionally kept outside the LGPL-2 MDX4OP core because the conversion profile is ported from DXconvert/TXconvert material distributed under GPL-3.0. The converter is licensed GPL-3.0-or-later; the existing core remains under its own licence.

## Current implementation

- `core/untFB01Data.pas`: byte-preserving 64-byte voice records and 48-voice raw bank files.
- `core/untFB01SysEx.pas`: FB-01 voice and bank SysEx framing, low/high nibble packing, per-block checksums, and parsing of the 0CH RAM1 two-block format.
- `untFB01Convert.pas`: native Pascal FB-01 to Yamaha 4OP VMEM conversion using the DXconvert 3.2.5-beta parameter tables and conversion profile.
- `untFB01Convert.pas`: reverse Yamaha 4OP VMEM to FB-01 voice conversion, including operator envelope, level, frequency, LFO, controller, transpose, and voice-name mapping.

## FB-01 data formats

- Voice record: 64 bytes; first seven bytes contain the voice name.
- Full voice bank: 48 records / 3,072 bytes.
- Voice SysEx: 64 bytes represented as 128 4-bit values, with an independently checked checksum.
- TXconvert-compatible bank SysEx: one 32-byte identifier block followed by 48 independently checksummed voice blocks.
- RAM1 bulk SysEx: the separate 0CH format with encoded block sizes 0x2000 and 0x1040.

Unknown and reserved bytes are retained in raw data records. The parser rejects invalid nibble data, truncated blocks, invalid counts, and checksum mismatches.

## Conversion profile and known limitations

The FB-01 to 4OP direction ports the DXconvert 3.2.5-beta `fb2vmm` mapping and its lookup tables. It supports TX81Z, DX21, DX11 and V50 target profiles. V50-specific negative level-scaling data is retained in the V50 extension fields. The Pascal implementation deliberately preserves repeated-byte and blank-name input records instead of silently replacing them with an initialization voice.

The reverse direction ports the principal `vmm2fb` field mapping. Fixed-frequency and fine-ratio ACED data is currently reduced to the nearest standard FB-01 ratio; the full `tx81z_dx21` transpose/frequency compensation routine remains to be ported. This loss is reported rather than hidden.

## Build and tests

The Free Pascal CI workflow builds the raw data, SysEx and conversion test programs. Tests cover raw record round-trips, single-voice SysEx, bank SysEx, checksum rejection, operator ordering, parameter conversion, and reverse conversion. CI status is the authority for whether the current commit passes.

The command-line front end and TFI/VGI import adapters are the next implementation stage. The old Python wrapper remains only as a comparison reference until the Pascal CLI has equivalent regression coverage.

## Licensing

The reference conversion engine is GPL-3.0. The converter code must remain separately distributed under GPL-3.0-or-later and must not be moved into the LGPL-2 core. The full GPL-3.0 text is available at https://www.gnu.org/licenses/gpl-3.0.txt.
