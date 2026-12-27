# DXconvert / TXconvert findings

## Executive result

The two archives are substantially more useful than a general-purpose patch converter reference. TXconvert already contains a complete FB-01 path: native FB-01 SysEx import, raw FB-01 voice-bank handling, FB-01-to-4OP conversion, 4OP-to-FB-01 conversion, and FB-01 SysEx/raw export. It also has importers for numerous librarian/editor formats.

This makes TXconvert a strong functional reference for MDX Tool. It does **not** mean its conversion is lossless or that its implementation can be copied into the current codebase.

## Confirmed package contents

Both archives contain the core modules:
- `DXconvert/fb01.py`: FB-01 parameter model, voice conversion, SysEx generation, text dump, and TFI/VGI import.
- `DXconvert/fourop.py`: shared Yamaha 4OP model and conversion helpers.
- `DXconvert/TXC.py`: TXconvert file detection/import, internal voice-bank manipulation, and FB-01 output.
- `DXconvert/vopm.py`, `DXconvert/rym2612.py`, `DXconvert/bohmorla.py`: additional source-format conversions.
- `txconvert.py` / `txconvert-gui.py`: command-line and GUI front ends.
- `FORMATS.txt`, `README.txt`, `CHANGES.txt`, `LICENSE.txt`: documentation and license.

## Native FB-01 data model and SysEx

### Internal voice representation

TXconvert's native FB-01 voice record is **64 bytes**. The first seven bytes are the seven-character voice name. The rest hold global/LFO/controller settings and four operator records. The code consistently treats banks as 48 voices:
- 64 bytes per voice;
- 48 voices per bank;
- 3,072 bytes per complete bank.

The raw `.fb1` output is headerless 8-bit data, 64 bytes per patch. This is a useful interchange format for MDX Tool because it is simple to validate and preserve independently of MIDI transport.

### SysEx import

The importer recognizes three FB-01 message families in `TXC.read2`:

1. **FB-01 RAM/ROM voice-bank dump**: Yamaha ID 0x43, FB-01 model ID 0x75; 48 voice records. Each voice is carried as 128 four-bit nibbles plus a checksum and decoded into 64 bytes.
2. **FB-01 bank-0 dump**: alternate header form, also 48 voices, with the voice data at a different header offset.
3. **FB-01 instrument voice message**: one 64-byte voice, again represented as 128 nibbles plus checksum.

The source checks each voice checksum when checksum validation is enabled. The importer also has a raw-data fallback that groups unrecognized input into 64-byte FB-01 records when FB-01 is the selected target.

### SysEx export

`fb01.fb2syx` writes either:
- a single-voice FB-01 message for a 64-byte voice; or
- a bank message containing the FB-01 voice-data label and 48 voice records.

Each 8-bit voice byte is split into low/high nibbles for transmission. The message includes checksums and the terminating F7 byte. `TXC.write_fb` selects raw `.fb1`, SysEx, MIDI-file, text, or VOPM output according to the output extension.

**Implementation implication:** keep the 64-byte voice record separate from the SysEx framing. The parser/serializer should operate on typed voice/bank data; a separate layer should encode/decode nibble-packed messages, validate checksums, and preserve headers/unknown bytes.

## FB-01 conversion paths

The source implements both directions:

- FB-01 -> Yamaha 4OP internal voice: `fb01.fb2vmm`
- Yamaha 4OP internal voice -> FB-01: `fb01.vmm2fb`
- FB-01 -> DX7 6OP voice: `fb01.fb2vmem`

TXconvert's final dispatch converts each 64-byte FB-01 voice to a 128-byte 4OP voice when the target is a DX/TX-family instrument, and converts each 128-byte 4OP voice to a 64-byte FB-01 voice when FB-01 is selected.

### Conversion is intentionally approximate

The code demonstrates why we should not call this a byte-preserving conversion:
- operator ordering is explicitly rearranged between FB-01 and the shared 4OP voice layout;
- operator frequency values are mapped through frequency tables and nearest-value lookup;
- output-level curves and algorithm/carrier-dependent adjustments are applied;
- key-level scaling and negative scaling have target-specific handling;
- detune, LFO speed/depth, controller assignment, transpose, portamento, and pitch-bend settings are remapped;
- voice names are shortened to seven characters for FB-01;
- some source fields are set to constants or approximated rather than represented exactly.

The stable 3.2.4 conversion uses a simpler output-level mapping. The 3.2.5 beta changes the FB-01/4OP level conversion substantially: it introduces a dedicated 4OP output curve, carrier adjustment, AME/KVS handling, and a special algorithm-5 feedback correction. The reverse conversion is also revised, including explicit AME handling and a different nearest-frequency selection. These changes are significant enough that MDX Tool should record which conversion profile/version was used.

Do not port the conversion as an opaque function. First create a field-by-field mapping table and identify which fields are exact, quantized, target-dependent, or dropped.

## Additional TXconvert importers relevant to FB-01

The source paths confirm these direct or indirect FB-01 routes:

| Source format / application | Evidence in source | FB-01 route |
|---|---|---|
| Native FB-01 SysEx banks and single voices | `TXC.read2` FB-01 message scanners | Direct native import |
| Raw `.fb1` | 64-byte fallback and `write_fb` | Direct raw voice records |
| Voyetra Patchmaster FB-01 | `.b16` parser; extracts two 48-voice banks | Direct FB-01 import |
| Caged Artist FB-01 | Special `.fb1` parser for a 2-bank container | Direct FB-01 import |
| Dr.T FB-01 / raw data | Headerless `.fb1` parser, 64-byte voice records | Direct FB-01 import |
| Synthworks FB-01 | `.fbd` parser reconstructs 49 voice records | Direct FB-01 import |
| Frederic Meslin FB-01 editor | `.fbv` branch is currently a TODO stub (`pass`) | Not implemented in inspected source |
| VOPM `.opm` | VOPM parser followed by `vopm2fb01` | Direct FB-01 voice conversion |\n| Voyetra Patchmaster `.b16` | Two banks of 48 voices extracted from its container | Direct FB-01 import |\n| CX5M `.vog` | 48 raw 64-byte voice records copied from the file payload | Direct FB-01 import |
| TFM Music Maker `.tfi` | `tfi2fb` | Direct FB-01 voice conversion |
| VGM Music Maker `.vgi` | `vgi2fb` | Direct FB-01 voice conversion |
| Inphonik RYM2612 XML | `rym2fb` | Direct FB-01 voice conversion |
| Bohm/Orla 12/24 and 4x9 | `bhm2fb` / `fourxnine2fb` | Experimental FB-01 conversion |
| TX81Z/DX11 and other 4OP sources | Broad TXconvert importer plus final `vmm2fb` stage | Convert through shared 4OP model |

Other useful non-FB-01 import families include MidiQuest TX81Z SQL, Bowker/Henderson/Michelson PAT, Musicode V50 VBL, X-OR V50/TX81Z, V50 disk formats, Emagic SoundDiver, Opcode Galaxy, M. Gregory TX81Z Programmer, Bryan Sutula and AudioGrill voice archives, cassette dumps, Korg DS8/707/Z3, Elka EK/EM44, PSS-480/580/680, Reface DX, and JSynthLib patchlib XML. Each should be treated as a separate format adapter, not as a single generic importer.

## Stable vs beta

The top-level format-detection branches in `TXC.read2` are the same in the inspected 3.2.4 and 3.2.5 beta source. The notable changes found in the FB-01 conversion functions are the output-level/AME/KVS/frequency-mapping revisions described above. The beta also adds a specific V50/YS data repair before normal parsing.

This means the stable package is already a substantial functional baseline; the beta is especially valuable for the improved FB-01 conversion math. Before selecting either as a compatibility target, add regression fixtures and compare outputs from both versions.

## Licensing constraint

Both DXconvert archives include the **GNU GPL version 3** license text. This repository currently carries the **GNU Library General Public License version 2 (June 1991)** and a project-specific linking exception. Do not copy or adapt DXconvert source code into the current LGPL-2-only codebase without resolving license compatibility first (for example, obtaining an additional license grant or making an explicit project licensing decision).

The immediate plan is to use the archive as a documented format and behavior reference and implement independently structured Pascal code. Keep source provenance recorded. This is a technical note, not legal advice.

## Recommended MDX Tool implementation sequence

1. Add an FB-01 raw voice/bank model: 64-byte voices, 48-voice banks, names, validation, and exact raw-byte preservation.
2. Add FB-01 SysEx parser/serializer for the three message families, including nibble packing and per-voice checksums.
3. Add tests using real FB-01 voice and bank dumps. Test both valid and invalid checksums, truncation, concatenated messages, and unknown trailing bytes.
4. Add a separate FB-01 <-> shared Yamaha 4OP conversion layer with a structured loss report. Do not merge this with raw SysEx parsing.
5. Implement and test the conversion mapping against known voices. Compare stable and beta conversion profiles, especially operator levels and frequencies.
6. Add format adapters one by one, starting with `.tfi`, `.vgi`, VOPM `.opm`, and the FB-01 librarian/editor formats for which real fixtures can be obtained.
7. Add a batch conversion workflow with per-file diagnostics and output manifests.

## Research artifacts

- `inspect_dxconvert.py`: archive inventory and source navigation report.
- `extract_dxconvert_paths.py`: targeted source excerpts for FB-01, TXconvert, and the shared 4OP conversion model.
- Dedicated GitHub Actions workflow: generates a downloadable report from both checked-in archives.

The generated inventory is a navigation aid. The format and conversion claims above were checked against the actual source paths in both archives, but MDX Tool compatibility is not yet implemented or validated.

## Native Pascal SysEx implementation note

The Free Pascal layer now handles the two documented bank-transfer shapes separately:
- Yamaha format 0CH RAM1 bulk dump: two nibble-packed, independently checksummed blocks (0x2000 and 0x1040 encoded bytes).
- TXconvert-compatible bank load/dump: a 32-byte nibble-packed identifier block followed by 48 independently checksummed 64-byte voice blocks (each 0x0100 encoded bytes).
- Single-voice bulk messages: 64-byte voices encoded as 128 low/high nibble bytes with a per-message checksum.

The bank writer emits the 49-block bank format; the parser recognizes both that format and the 0CH RAM1 transfer. The voice writer uses the FB-01 instrument message form (0x28..0x2F). Checksum and nibble-order handling is covered by synthetic round-trip tests; real FB-01 captures are still required for hardware validation.

## FB-01 fixture gap

The existing `BobanSpasic/4OP_SysEX` repository was checked as a possible validation corpus. Its current 243-file tree contains DX11, DX21, DX100, and V50 material, but no FB-01-named fixtures. It can validate the 4OP side of a conversion, but it does not replace native FB-01 input/output fixtures.

Before claiming FB-01 compatibility, add at least:
- one single-voice FB-01 parameter SysEx dump;
- one 48-voice FB-01 bank dump;
- one alternate bank-0 dump if available;
- one instrument 1-8 message if available;
- one raw `.fb1` bank or voice file;
- examples containing non-default operator scaling, AME, detune, frequency mode, controller assignment, and transpose values.

For robust round-trip validation, retain original dumps and record their source/device/firmware where known. The parser can be developed with synthetic fixtures first, but real-hardware dumps are required before claiming full correctness.
