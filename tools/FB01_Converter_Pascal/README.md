# Native Free Pascal FB-01 converter

This is a separate Free Pascal converter application/library. It is intentionally kept outside the LGPL-2 MDX4OP core because the conversion profile is ported from DXconvert/TXconvert material distributed under GPL-3.0. The converter is licensed GPL-3.0-or-later; the existing core remains under its own licence.

## Command line

Build the executable from the repository root:

```sh
fpc -Fu./core -Fu./tools/FB01_Converter_Pascal -FE./bin -FU./lib tools/FB01_Converter_Pascal/fb01_converter.lpr
```

Commands:

- `fb01_converter --from-fb01 input.fb1 output.vmm|output.syx [model]`
- `fb01_converter --from-fb01 input.syx|input.mid output.vmm|output.syx [model]`
- `fb01_converter --to-fb01 input.vmm|input.syx|input.mid output.fb1|output.syx [model]`
- `fb01_converter --to-fb01 input.tfi|input.vgi output.fb1|output.syx [model]`
- `fb01_converter --to-4op input.tfi|input.vgi output.vmm|output.syx [model]`

Raw `.fb1` files contain 64-byte voices; raw `.vmm` files contain 128-byte Yamaha 4OP records. The converter accepts Yamaha 4OP VCED/extension SysEx and VMEM bank SysEx, either as raw .syx streams or SysEx events embedded in Standard MIDI Files (.mid). FB-01 SysEx output supports one voice or a complete 48-voice bank. For intermediate voice counts, use raw `.fb1` output.

## Current implementation

- `core/untFB01Data.pas`: byte-preserving 64-byte voice records and 48-voice raw bank files.
- `core/untFB01SysEx.pas`: FB-01 voice and bank SysEx framing, low/high nibble packing, per-block checksums, and parsing of the 0CH RAM1 two-block format.
- `untFB01Convert.pas`: native Pascal FB-01 to Yamaha 4OP VMEM conversion using the DXconvert 3.2.5-beta parameter tables and conversion profile.
- `untFB01Convert.pas`: reverse Yamaha 4OP VMEM to FB-01 voice conversion, including operator envelope, level, frequency, LFO, controller, transpose, and voice-name mapping.
- `untFB01Convert.pas`: native TFI and VGI import adapters, including the VGI AMS/PMS byte.
- `fb01_converter.lpr`: standalone CLI for the supported conversions above.

## FB-01 data formats

- Voice record: 64 bytes; first seven bytes contain the voice name.
- Full voice bank: 48 records / 3,072 bytes.
- Voice SysEx: 64 bytes represented as 128 4-bit values, with an independently checked checksum.
- TXconvert-compatible bank SysEx: one 32-byte identifier block followed by 48 independently checksummed voice blocks.
- RAM1 bulk SysEx: the separate 0CH format with encoded block sizes 0x2000 and 0x1040.

Unknown and reserved bytes are retained in raw data records. The parser rejects invalid nibble data, truncated blocks, invalid counts, checksum mismatches, and frames missing the mandatory F7 terminator. An invalid or unterminated frame does not contribute partial voices to the result.

## Conversion profile and known limitations

The FB-01 to 4OP direction ports the DXconvert 3.2.5-beta `fb2vmm` mapping and its lookup tables. It supports TX81Z, DX21, DX11 and V50 target profiles. V50-specific negative level-scaling data is retained in the V50 extension fields. The Pascal implementation deliberately preserves repeated-byte and blank-name input records instead of silently replacing them with an initialization voice.

The reverse direction ports the principal `vmm2fb` field mapping. The raw 128-byte VMEM interchange record does not contain the separate ACED/ACED2 SysEx extension blocks, so those fixed-frequency and fine-ratio fields cannot be inferred from a `.vmm` file. The extension-aware API and the CLI's decoded VCED SysEx path now retain ACED/ACED2 data; fixed-frequency and fine-ratio values are reduced to the nearest standard FB-01 ratio and the loss is reported per operator. Raw `.vmm` and VMEM-bank inputs correctly do not invent those extension values. The full `tx81z_dx21` transpose/frequency compensation routine remains to be ported.

The TFI/VGI adapters follow the source converter's 42-byte TFI and 43-byte VGI layouts. Unsupported lengths are rejected rather than partially interpreted.

## Tests

The Free Pascal CI workflow builds the raw data, SysEx, conversion, TFI/VGI and CLI tests. Coverage includes raw round-trips, single-voice SysEx, bank SysEx, checksum rejection, operator ordering, parameter conversion in both directions, malformed TFI lengths, and CLI conversion round-trips. CI status is the authority for whether the current commit passes.

## Licensing and attribution

The port follows the DXconvert 3.2.5-beta FB01/fourop conversion profile. Original FB-to-DX7 conversion work: Sean Bolton; Python port and improvements: Martin Tarenskeen. The converter is GPL-3.0-or-later; see `COPYING` and https://www.gnu.org/licenses/gpl-3.0.txt. Do not move GPL conversion code into the LGPL-2 MDX4OP core.
