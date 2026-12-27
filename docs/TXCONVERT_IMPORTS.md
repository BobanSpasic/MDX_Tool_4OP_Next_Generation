# TXconvert import interoperability

This document separates three different things that are easy to conflate:

1. **Native MDX4OP import adapters** — Pascal code in `core/untTXImport.pas`; no TXconvert runtime is required.
2. **FB01_Converter** — a separate process that runs the upstream GPL-3 TXconvert engine. It provides TXconvert's broader import and FB-01 conversion paths without linking GPL code into MDX4OP.
3. **Research-only formats** — identified in TXconvert source but not yet implemented or validated in MDX4OP.

## Native MDX4OP import adapters

Run the native adapters or the full TXconvert-backed import bridge:

```text
MDX4OP_CLI --import-tx <source-file> <output-directory> [dx21|tx81z|dx11|v50]
MDX4OP_CLI --import-txconvert <source-file> <output-directory> [dx21|tx81z|dx11|v50]
```

`--import-tx` uses only the independent Pascal adapters below. `--import-txconvert` launches the separate GPL-3 TXconvert process in `to-4op` mode and can therefore use the wider upstream format set. It requires Python 3 and the checked-in DXconvert archive (or a configured wrapper path). The output directory must not already contain `.syx` files; this avoids mixing new imports with stale patches. Set `PYTHON` to select the Python executable or `MDX_TXCONVERT_WRAPPER` to override the wrapper location. The result is standard 4OP voice SysEx in the selected output directory.

The command writes one standard voice SysEx file per imported voice and an `import-manifest.txt`. It preserves the source file and refuses unknown layouts.

| Source | Native support | Detection / handling |
|---|---|---|
| X-OR TX81Z `.txz` | Implemented | 32 raw 128-byte VMM records; exact sample size check. |
| Voyetra SIDEMAN/PATCHMASTER TX81Z `.b15` | Implemented | Signature plus fixed 32-voice record region. |
| X-OR V50 `.v5b` | Implemented | 100 raw 128-byte records; exact size check. |
| Musicode V50 `.vlb` | Implemented | YSVL signature and 100-voice payload at the observed offset. |
| Yamaha V50 YS S/V and V50SYN disk images | Implemented | Two observed 32 KiB layouts; 4 banks × 25 voices. |
| Yamaha V50 internal disk files `.iNN` / `.vNN` | Implemented | Bounded extraction of up to 100 records; applies the observed byte-86 disk encoding transform. |
| M. Gregory TX81Z Programmer `.tx8` | Implemented | TX81Z signature and 173-byte record stride; 128-byte VMM record extracted from each record. |
| CX5M YRM305 DX21 `.d21` | Implemented | 32 73-byte VMEM records; remaining extension bytes use initialized defaults. |
| MidiQuest TX81Z SQL `.sql` | Implemented | LIST root, Yamaha TX81Z identifier and bounded marker-relative VMM records. |
| Bowker/Henderson/Michelson TX81Z/DX11 `.pat` | Implemented | 129-byte ACED/VCED records decoded through the existing voice decoder. |
| Emagic SoundDiver TX81Z `.lib` | Implemented | MROF/TNEL records; compact VMM sections and variable-length names reconstructed. |
| Opcode Galaxy TX81Z `.lib` | Implemented | Fixed 32-voice 84-byte records and the observed compact voice collection layout. |
| Tim Thompson Glib raw bank `.dx1` | Implemented | 0xDD header and 4096-byte raw bank. |
| Headerless `.vmm` / `.bin` | Implemented | 128-byte records; use only when the file is known to contain raw VMM data. |

The importer initializes missing fields for compact records; it does not infer undocumented bytes. For V50 disk formats, the byte-86 transformation is format-specific and is not applied to other imports.

## Separate FB01_Converter

See [FB01_Converter README](../tools/FB01_Converter/README.md).

The wrapper runs the bundled TXconvert engine as a separate GPL-3 process. It supports conversion to FB-01, from FB-01 to 4OP, and general source-to-4OP conversion. MDX4OP's `--import-txconvert` command uses the latter mode, so TXconvert's wider source-format import paths are available from the MDX4OP CLI without linking GPL code into the Pascal executable.

| Source family | TXconvert FB-01 path | Notes |
|---|---|---|
| Native FB-01 SysEx and raw `.fb1` | Implemented upstream | Single voices and 48-voice banks; nibble packing and checksums handled by TXconvert. |
| Voyetra Patchmaster `.b16` | Implemented upstream | Two 48-voice banks. |
| Caged Artist `.fb1`, Dr.T/raw FB-01 `.fb1` | Implemented upstream | Separate container/raw layouts; extension alone is not enough to identify which one. |
| Synthworks `.fbd` | Implemented upstream | 49-record import path. |
| CX5M `.vog` | Implemented upstream | 48 raw 64-byte voice records. |
| VOPM `.opm` | Implemented upstream | VOPM-to-FB-01 conversion. |
| TFM `.tfi`, VGM `.vgi` | Implemented upstream | Compact 4OP source formats converted to FB-01. |
| Inphonik `.rym2612` | Implemented upstream | XML source format. |
| Bohm/Orla 12/24 and 4x9 | Experimental upstream | Treat output as experimental and compare on hardware. |
| Frederic Meslin `.fbv` | Not implemented upstream | The inspected importer is a TODO stub. |

To convert a compact format such as TFI/VGI into Yamaha 4OP output, the separate tool can be used in two explicit stages: source-to-FB-01, then FB-01-to-TX81Z. This keeps the GPL conversion engine isolated from the native MDX4OP parser.

## Remaining MDX4OP-native work

The following TXconvert imports are not yet implemented as native Pascal adapters: JSynthLib `.patchlib.xml`, VOPM `.opm`, TFI/VGI, PSS/PSSED libraries, Korg DS8/707/Z3, Elka EK/EM44, Bohm/Orla, cassette WAV/CAS/TXT, and several legacy archive/container variants. Some of these are supported by the separate FB01_Converter path; that is not the same as native MDX4OP support.

## Validation and limitations

- Synthetic regression tests cover TX81Z raw bank, PAT, SoundDiver, Opcode Galaxy and V50 YS S/V import.
- The current importer is compiled and tested by the Free Pascal CI workflow.
- No real-world fixtures for every proprietary librarian format are included. Exact byte layouts and output should be checked against user-owned sample files.
- Cross-model conversion is not lossless. Frequency ratios, level curves, scaling, controller routing, modulation and names can be quantized or remapped.
- The TXconvert 3.2.4 and 3.2.5 beta conversion algorithms differ. The FB01_Converter exposes both engine versions and defaults to beta; retain the source and compare results on hardware.
