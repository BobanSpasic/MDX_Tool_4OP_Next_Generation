# TXconvert import interoperability

This document separates the native MDX4OP import adapters from the separate FB-01 conversion application and from formats that remain research-only.

1. **Native MDX4OP import adapters** — Pascal code in `core/untTXImport.pas`; no Python or TXconvert runtime is required.
2. **FB01_Converter_Pascal** — a separate native Free Pascal GPL-3-or-later executable. It ports the FB-01 conversion profile and supports raw/SysEx FB-01, Yamaha 4OP VMEM/VCED, TFI and VGI.
3. **Research-only formats** — identified in DXconvert/TXconvert source but not yet implemented or validated in either Pascal application.

## Native MDX4OP import adapters

Use the direct native adapters for the formats listed below:

```text
MDX4OP_CLI --import-tx <source-file> <output-directory> [dx21|tx81z|dx11|v50]
MDX4OP_CLI --import-fb01 <input.tfi|input.vgi> <output-directory> [dx21|tx81z|dx11|v50]
```

`--import-tx` uses the independent Pascal adapters. `--import-fb01` invokes the separate native Pascal converter for TFI/VGI sources and writes standard Yamaha 4OP voice SysEx. `--import-txconvert` remains as a backwards-compatible alias for `--import-fb01`; it no longer launches Python or the TXconvert runtime.

The output directory must not already contain `.syx` files. This avoids mixing new imports with stale patches. The source file is preserved.

| Source | Native MDX4OP support | Detection / handling |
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

## Separate native FB-01 converter

See [FB01_Converter_Pascal README](../tools/FB01_Converter_Pascal/README.md).

The converter is a native Free Pascal executable, separate from the MDX4OP core because its conversion profile is GPL-3.0-or-later. It does not launch Python or call TXconvert at runtime.

| Source family | Pascal support | Notes |
|---|---|---|
| Native FB-01 raw `.fb1` | Implemented | 64-byte voice records; 48 voices per raw bank. |
| Native FB-01 SysEx `.syx` / MIDI `.mid` | Implemented | Voice and bank dumps; nibble packing and checksums are validated. SMF SysEx events are assembled before parsing. |
| Yamaha 4OP raw VMEM `.vmm` | Implemented | 128-byte records. |
| Yamaha 4OP VCED/extension and VMEM SysEx | Implemented | Reads VCED plus supported extension blocks and 32-voice VMEM bank dumps. |
| TFM `.tfi` | Implemented | 42-byte source layout to FB-01 or directly to Yamaha 4OP. |
| VGM `.vgi` | Implemented | 43-byte source layout; preserves the AMS/PMS byte. |
| Voyetra Patchmaster `.b16`, Caged Artist/Dr.T FB-01 variants, Synthworks `.fbd`, CX5M `.vog`, VOPM `.opm`, RYM2612 XML, Bohm/Orla | Research only | These remain in the source research matrix; no Pascal adapter is claimed yet. |
| Frederic Meslin `.fbv` | Not implemented upstream | The inspected importer is a TODO stub. |

Commands:

```text
fb01_converter --from-fb01 input.fb1 output.vmm [model]
fb01_converter --from-fb01 input.syx output.syx [model]
fb01_converter --to-fb01 input.vmm output.fb1 [model]
fb01_converter --to-fb01 input.syx output.fb1 [model]
fb01_converter --to-fb01 input.tfi|input.vgi output.fb1 [model]
fb01_converter --to-4op input.tfi|input.vgi output.vmm|output.syx [model]
```

The reverse conversion reports when fixed-frequency/fine-ratio ACED data must be reduced to a standard FB-01 ratio. The full DXconvert transpose/frequency compensation routine is still outstanding. Keep original files and verify results on hardware.

## Remaining MDX4OP-native work

The following source formats still need native Pascal adapters: JSynthLib `.patchlib.xml`, VOPM `.opm`, PSS/PSSED libraries, Korg DS8/707/Z3, Elka EK/EM44, Bohm/Orla, cassette WAV/CAS/TXT, and several legacy archive/container variants. TFI/VGI are handled by the separate native FB-01 converter; that does not make them part of the generic `--import-tx` parser.

## Validation and limitations

- Synthetic regression tests cover TX81Z raw bank, PAT, SoundDiver, Opcode Galaxy and V50 YS S/V import.
- The FB-01 converter CI builds and tests raw data, SysEx, both conversion directions, TFI/VGI and CLI round-trips.
- No real-world fixtures for every proprietary librarian format are included. Exact byte layouts and output should be checked against user-owned sample files.
- Cross-model conversion is not lossless. Frequency ratios, level curves, scaling, controller routing, modulation and names can be quantized or remapped.
- The native Pascal conversion profile follows DXconvert 3.2.5-beta. The older 3.2.4 stable conversion curves have not yet been ported.
