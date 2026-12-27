# MDX_Tool_4OP_Next_Generation

A Lazarus / Free Pascal toolkit for inspecting, validating, repairing and converting Yamaha 4-operator SysEx data, plus separate universal MIDI SysEx and format-oriented MidiQuest extractors.

This repository is a clean successor to [MDX_Tool_4OP](https://github.com/BobanSpasic/MDX_Tool). The original project remains separate and is not modified by this repository.

## Testing with your own files

See [Real-file testing guide](docs/REAL_FILE_TESTING.md) for build instructions, safe read-only inspection commands, split/join checks, and a recommended test corpus. Start with copies of your files and retain untouched originals.

## Applications

| Application | Purpose |
|---|---|
| `MDX4OP_CLI` | Command-line SysEx inspection and, as the Yamaha modules mature, validation, repair, conversion and batch processing. |
| `MDX4OP_GUI` | Lazarus desktop front end. It is intended to call the same core units as the CLI. |
| `MidiQuest_Extractor` | Standalone, instrument-independent MidiQuest container inspector and extractor. |
| `MIDI_SysEx_Extractor` | Standalone, model-independent Standard MIDI File SysEx extractor for formats 0, 1 and 2. |
| `tools/FB01_Converter_Pascal` | Native Free Pascal FB-01 converter (separate GPL-3-or-later executable), including raw/SysEx, TFI/VGI and Yamaha 4OP conversion. |

## Important design decisions

* MidiQuest container parsing is independent of Yamaha and independent of any particular synth.
* Known container structures are parsed conservatively. Unknown chunks and records are retained as raw data and described in the manifest.
* Embedded standard MIDI SysEx messages are extracted without interpreting their manufacturer or instrument.
* Instrument-specific interpretation is a later, optional layer (for example Yamaha 4OP VCED/VMEM).
* Parsing and extraction must never silently modify the source file.
* Repair operations must be explicit, report every change, and preserve an untouched source copy.
* Model-specific parameter rules must not be mixed. In particular, DELAY and EFEDS are not TX81Z/DX11 sections.
* The CLI and GUI share core units; there must not be two separate implementations of file parsing.

## Current status

Implemented and under regression testing:

* Bounded IFF/FORM and RIFF chunk walking, including embedded chunk candidates in opaque wrappers.
* Generic raw SysEx scanning and Standard MIDI File track parsing, with manufacturer-independent SysEx extraction.
* Separate universal MIDI SysEx extractor: preserves raw F0/F7 event records, reconstructs continued SysEx messages per track, retains standalone F7 escape events, and writes unterminated messages as partial files with a manifest.
* Original container preservation, raw chunk extraction and forensic manifests.
* Ported Yamaha 4OP voice and bank records, with packed-layout checks and SHA-256 fingerprints.
* Strict VCED/VMEM framing and checksum checks; explicit DX21, TX81Z, DX11 and V50 extension policies, including documented extension-first serialization order.
* V50-only parameter range validation, deliberately kept separate from TX81Z/DX11 validation.
* CLI commands for analysis, batch inspection, bank voice listing, model-aware split/join, voice hashing, pairwise comparison, duplicate detection, checksum-only repair and V50-only normalization.
* GUI workflows for analysis, bank listing, splitting, joining, checksum repair and V50-only normalization.
* Separate, instrument-independent `MidiQuest_Extractor` for ZIP/SQZ packages, generic IFF/RIFF chunk inventories, raw and SMF SysEx extraction, SQLB libraries, standalone FORM BANK records, payload profiling/comparison, directory-tree comparison, and multi-model instrument INI comparison.
* Archive extraction rejects traversal paths, symbolic links and duplicate normalized entry paths; recursive directory scans skip symbolic links. CI exercises these rejection paths and publishes the tested Linux x86-64 CLI binaries.

See the [format support matrix](docs/FORMAT_MATRIX.md) and [TXconvert import coverage](docs/TXCONVERT_IMPORTS.md) for the exact current coverage. FB-01 conversion is intentionally a separate native Pascal tool: see [FB01_Converter_Pascal](tools/FB01_Converter_Pascal/README.md). This is not yet a claim that every historical MidiQuest container version has been reverse-engineered. The current generic parser recognizes common chunk structures and Standard MIDI Files; proprietary legacy layouts still need real samples and verified format handlers. Unknown data is preserved rather than guessed.
 
## Build

See [build instructions](docs/BUILDING.md) for Linux, Windows and Lazarus setup. Open each `.lpi` project in Lazarus, or compile with Free Pascal (FPC) using the project unit paths.

* `apps/MIDI_SysEx_Extractor/MIDI_SysEx_Extractor.lpr` (standalone FPC application)
* `projects/MidiQuest_Extractor/MidiQuest_Extractor.lpi`
* `projects/MDX4OP_CLI/MDX4OP_CLI.lpi`
* `projects/MDX4OP_GUI/MDX4OP_GUI.lpi`

The GUI project requires the Lazarus LCL. The command-line projects do not.

## Command-line usage

Inspection and validation commands are read-only. Every output-producing command requires a separate explicit output path or directory and preserves the input:

\`\`\`text
MDX4OP_CLI --info <file>
MDX4OP_CLI --scan-sysex <file>
MDX4OP_CLI --batch <directory>
MDX4OP_CLI --voices <bank-file>
MDX4OP_CLI --split <bank-file> <output-dir> [dx21|tx81z|dx11|v2|v50]
MDX4OP_CLI --join <input-dir> <output-file> [dx21|tx81z|dx11|v2|v50]
MDX4OP_CLI --hash <voice-file> [level]
MDX4OP_CLI --compare <voice1.syx> <voice2.syx> [level]
MDX4OP_CLI --dupes <directory> [level]
MDX4OP_CLI --normalize-v50 <input.syx> <output.syx>
MDX4OP_CLI --repair-checksums <input-file> <output-file>
MDX4OP_CLI --validate-v50 <file>
\`\`\`

The batch command recursively scans `.syx`, `.mid` and `.midi` files. Voice listing, model-aware bank splitting/joining, SHA-256 voice fingerprints, and an initial set of TXconvert-compatible source import adapters are now available. `--import-tx` writes one standard Yamaha 4OP voice SysEx file per imported voice plus an `import-manifest.txt`. The initial adapters handle X-OR TX81Z (`.txz`), Voyetra TX81Z (`.b15`), X-OR V50 (`.v5b`), Musicode V50 (`.vlb`), Yamaha V50 YS S/V and V50SYN disk images plus internal `.iNN`/`.vNN` files, M. Gregory TX81Z Programmer (`.tx8`), CX5M YRM305 (`.d21`), MidiQuest TX81Z SQL (`.sql`), the Tim Thompson raw 4OP bank (`.dx1`), and headerless 128-byte VMM records (`.vmm`/`.bin`). PAT, SoundDiver and Opcode Galaxy have dedicated native Pascal adapters. TFI/VGI import is provided by the separate native Free Pascal FB-01 converter (`--import-fb01`); the old `--import-txconvert` switch remains as a TFI/VGI-only alias and no longer launches Python. VOPM and other remaining compact formats still need dedicated adapters. The importer refuses unknown layouts rather than guessing. V50 parameter validation and normalization are explicitly opt-in; normalization refuses unknown/non-V50 extensions, never overwrites the input, and leaves DELAY/EFEDS data outside the V50 profile. Checksum repair only changes checksum bytes on otherwise well-formed frames and refuses malformed data. Broader heuristic repair, non-V50 normalization profiles, file renaming and advanced MidiQuest native-container recovery remain to be migrated. See [CLI migration notes](docs/CLI_MIGRATION.md).

## Universal MIDI SysEx extractor

Build with Free Pascal:

```sh
fpc -Fu./core -FE./bin -FU./lib apps/MIDI_SysEx_Extractor/MIDI_SysEx_Extractor.lpr
```

Usage:

```text
MIDI_SysEx_Extractor <input.mid|input.midi> <empty-output-directory>
MIDI_SysEx_Extractor --help
```

The utility is independent of Yamaha and any other manufacturer. It supports Standard MIDI File formats 0, 1 and 2 and scans every track. Each original F0/F7 event is preserved under `events/` with its status byte and exact event payload. F0 messages completed in one event or continued through subsequent F7 events are reconstructed as ordinary `.syx` files. F7 events without a pending F0 message are preserved as standalone escape-event binary files. Unterminated F0 messages are retained as `.partial.syx` rather than discarded. A `manifest.txt` records source offsets, track numbers, event status, message counts and extraction notes. The output directory must be empty; the input MIDI file is never modified.

This is a byte-preserving event extractor, not a MIDI player or manufacturer-specific decoder. It does not infer device identity, strip manufacturer bytes, rewrite checksums, or claim that an arbitrary F7 escape payload is a complete SysEx message.

See [the standalone MIDI SysEx extractor documentation](apps/MIDI_SysEx_Extractor/README.md) for its exact output layout and F0/F7 handling.

## MidiQuest extractor usage

```text
MidiQuest_Extractor --help
MidiQuest_Extractor <input-file> <output-directory>
MidiQuest_Extractor --scan-only <input-file>
MidiQuest_Extractor --zip-list <archive.zip>
MidiQuest_Extractor --zip-extract <archive.zip> <output-directory>
MidiQuest_Extractor --sqz-list <module.sqz>
MidiQuest_Extractor --sqz-extract <module.sqz> <output-directory>
MidiQuest_Extractor --mq-inspect <driver-resource-file>
MidiQuest_Extractor --mq-ini-inspect <instrument.ini>
MidiQuest_Extractor --mq-ini-compare <ini1> <ini2> [ini3 ...]
MidiQuest_Extractor --sqlb-extract <library.sql> <output-directory>
MidiQuest_Extractor --form-bank-extract <input-file> <output-directory>
MidiQuest_Extractor --form-bank-profile <input-file>
MidiQuest_Extractor --form-bank-compare <extracted-payload-directory>
MidiQuest_Extractor --chunk-list <input-file>
```

Run `MidiQuest_Extractor --help` to print the complete command list. The `--chunk-list` command prints a bounded inventory of chunk IDs, offsets, sizes, parent indexes, nesting depth, byte order and scanner warnings without extracting or interpreting payloads. It is intended for surveying `.SQG` set files and other wrappers before format-specific decoding. CI publishes the supplied `.SQG` inventories as the `midiquest6-sqg-chunk-inventory` artifact. The `--form-bank-extract` command independently finds `FORM BANK` records without requiring a `LIST SQLB` root, exports each complete bank record, writes immediate child chunks as raw header-plus-payload files under `chunks/`, and writes each child payload without its eight-byte chunk header under `payloads/`. It does not assume that any child is SysEx or voice data. The read-only `--form-bank-profile` command reports each immediate child chunk's ID, offset, payload length, SHA-256 (up to a 16 MiB per-payload safety limit), first/last 16 bytes, and printable ASCII runs of at least four bytes. Payloads larger than the 16 MiB safety limit are not loaded wholesale: only their edge bytes are read, and hashing/printable-run scanning are explicitly skipped. It is a comparison aid, not a field decoder; offsets and strings are observations, and the source bytes are never changed. The separate `--form-bank-compare` command recursively compares extracted `*.payload.bin` sidecars by child chunk ID and exact payload length, reporting invariant/variable byte positions and all exact duplicate pairs using direct byte comparisons. It keeps singleton ID/length groups visible (important when one payload has a different size), compares exact-length groups only, and does not infer field meanings. CI runs it over all 20 supplied `.VBK`, `.VCE` and `.SQG` samples and publishes the reports as `midiquest6-form-bank-metadata-profiles`. The generic `--directory-compare` command compares two recursively scanned directory trees without relying on instrument names or file extensions. It emits a SHA-256 inventory for each side and classifies same-path identical files, same-path size changes, same-path byte changes, identical content at different paths (rename candidates), and files found on only one side. It uses SHA-256 as a prefilter and direct byte comparison before confirming identity; paths are case-sensitive and unreadable files are listed as skipped. The `--mq-ini-compare` command compares the `[Instrument]` sections of two or more MidiQuest instrument INI files. It reports differing settings, effective driver-slot mappings (`IDn`, `Insn`, `Auton`), resource-file presence, duplicate source keys, and missing driver slots. Duplicate entries are preserved in the diagnostic report even though the effective setting uses the last occurrence. The command is read-only and does not rewrite source INIs. CI publishes a MidiQuest 6 versus MidiQuest 12.2 comparison report and a separate MidiQuest 12.2 module-root comparison.

SQZ module inspection is separate from native MidiQuest patch/library parsing. The four supplied MidiQuest 12.2 modules have a verified `SQZ ` header, a little-endian member count, and length-prefixed names plus gzip-compressed member payloads. `--sqz-list` reports those members; `--sqz-extract` decompresses them and rejects unsafe paths and duplicate names. The parser validates member boundaries and requires the declared member sequence to consume the entire file. This is a sample-verified SQZ layout, not a claim that every historical SQZ revision is identical. `--mq-inspect` inspects the sample-verified `MQTMGLBL` resource header/record directory and `FORM SYSX` SysXMap descriptor records, `FORM SQD3` string/layout resources, and `FORM SYN9` instrument-channel resources. For SysXMap DATA records it also reports the 20-byte raw header, selector table, bounded SysEx template (hex and printable-ASCII views), trailing metadata, and whether the DESC count matches the number of DATA chunks. Selector values are shown as possible 16.16 fixed-point values, not assigned undocumented meanings. SYN9 output exposes the four CHNL bytes and FILE resource-name payload. SHDR, TRAN, RECV, AUDI and XTRA remain semantically opaque, but the inspector reports each chunk's byte length, number of distinct byte values, byte-frequency Shannon entropy and first 24 bytes as a forensic fingerprint. These statistics help compare resources; they do not identify compression, encryption or field meanings. It reports unparsed tails and unknown bytes rather than inventing field meanings.

ZIP inspection is separate from native MidiQuest parsing. `--zip-list` reports archive entry names, sizes, compression methods and CRC values. `--zip-extract` decompresses the archive using Free Pascal's FCL Zipper unit, rejects traversal paths and symbolic links, and writes entries beneath the requested output directory. Run the normal extractor on individual extracted files to inspect their contents; a ZIP entry's extension is not treated as proof of its internal format.

The `--sqlb-extract` handler is a sample-verified extractor for MidiQuest library files with a top-level `LIST SQLB` structure. It preserves library-level `PROP` records and complete `FORM BANK` records, writes each direct `BODY` payload unchanged, and records other bank chunks and their offsets in the manifest. Complete `F0...F7` byte-pattern candidates found inside BODY payloads are additionally exported as raw `.bin` sidecars under each bank's `frames/` directory; these candidates are not semantically decoded or assumed to belong to a particular synth. The manifest also includes BODY size, duplicate, boundary-byte, byte-position, SysEx-frame-boundary and trailing-byte analyses. The supplied MidiQuest 6 `DX7.SQL` fixture contains 5,697 bank records; these counts and observations are sample-specific and do not imply that all MidiQuest library generations use the same layout.

The output directory contains:
* `manifest.txt` — container/chunk offsets, sizes, signatures, source SHA-256 and extraction notes.
* `raw/original_container.bin` — byte-for-byte source copy, so unknown structures are never lost.
* `chunks/` — raw payloads of recognized chunks, retained for forensic inspection.
* `sysex/` — raw embedded SysEx frames, named by source offset.
* `midi_sysex/` — SysEx events recovered from Standard MIDI File tracks.

## Roadmap

1. Expand malformed-input tests and fuzz the generic container and SMF parsers.
2. Add verified native Sound Quest Set/Library/Collection and legacy container handlers from real sample files.
3. Add PCED/PMEM performance-data parsing and model-specific conversion support.
4. Add non-V50 parameter range tables and safe normalization profiles.
5. Complete remaining legacy CLI operations (rename, crop, transcribe and richer recovery reports).
6. Extend the Lazarus GUI with ACED/ACED2 frame inspection and batch workflows; add Windows/macOS build coverage.
7. Add regression fixtures for each supported generation and document provenance/licensing.

## Contributing test material

For each MidiQuest sample, record the MidiQuest version, operating system if known, instrument/plugin name, and whether the file is an untouched original. Do not publish copyrighted commercial libraries without permission. Small synthetic fixtures and user-owned test containers are preferred.

## License and provenance

The ported Yamaha 4OP voice, bank and parameter-table modules retain their original modified-LGPL notices from Boban Spasic's [MDX_Tool_4OP](https://github.com/BobanSpasic/MDX_Tool_4OP). The repository includes both `COPYING.modifiedLGPL.txt` and the referenced `COPYING.LGPL.txt`. Preserve these notices when redistributing or modifying those modules.

Newly written modules are covered by the repository's project license once finalized. The MidiQuest parser and other new code must not be assumed to share the modified-LGPL terms automatically. Third-party notices and licenses must be reviewed before distributing binaries.


## Lazarus GUI

The three-column Lazarus GUI is implemented and builds in CI on Linux x86-64. See the [GUI quick guide](docs/GUI_USER_GUIDE.md) for operating instructions. The left and middle panes follow the Librarian-tab layout from [MiniDexedLibrarian](docs/GUI_MINIDEXED_LIBRARIAN_REFERENCE.md): folder/file selection on the left, voice/record list and diagnostic log in the middle. The right pane is MDX Tool's source-aware hex and parameter inspector.

The inspector currently provides verified VMEM and VCED payload mappings, color-coded parameter groups, source offsets, and bidirectional parameter/byte highlighting. VMEM AMEM and AMEM3 fields are distinguished from separate ACED/ACED2 SysEx extension frames. The latter are reported by the parser but are not yet separate inspector records. Unverified packed bitfields remain raw bytes, unknown data stays visible, and large voice/diagnostic lists are capped to keep the UI responsive.

The Linux GUI binary is published as the `mdx4op-gui-linux-x86_64` artifact in successful [Lazarus GUI workflow runs](https://github.com/BobanSpasic/MDX_Tool_4OP_Next_Generation/actions/workflows/lazarus-gui.yml).
