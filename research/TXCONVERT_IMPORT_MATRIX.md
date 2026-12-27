# TXconvert import compatibility matrix

This matrix records the import branches inspected in DXconvert 3.2.4 and 3.2.5 beta. "FB-01 route" means what happens when TXconvert is run with FB-01 selected as the target. It is not a guarantee that every file variant has been tested.

| Source / application | File format or signature | Import route to FB-01 | Status / caveat |
|---|---|---|---|
| Yamaha FB-01 native bulk bank | FB-01 RAM/ROM SysEx | Direct 64-byte voice records | Native parser; checksum can be checked |
| Yamaha FB-01 bank 0 | Alternate FB-01 bank SysEx header | Direct 64-byte voice records | Native parser; alternate header offset |
| Yamaha FB-01 instrument | Instrument 1–8 SysEx message | Direct single voice | Native parser |
| Raw FB-01 | `.fb1`, 64 bytes per voice | Direct raw records | Headerless raw fallback |
| Caged Artist FB-01 | Special 8,768-byte `.fb1` container | Direct two-bank extraction | Dedicated layout |
| Dr.T FB-01 / raw | `.fb1` raw data | Direct raw records | The inspected branch copies 48 records |
| Voyetra Patchmaster FB-01 | `.b16`, 20,837 bytes | Direct extraction of two 48-voice banks | Dedicated container layout |
| Synthworks FB-01 | `.fbd`, 2,450 bytes | Direct reconstruction of 49 records | Dedicated container layout |
| CX5M VOG | `.vog`, 3,079 or 3,111 bytes | Direct extraction of 48 voices | Fixed offset/payload layout |
| Frederic Meslin FB-01 editor | `.fbv`, 354 bytes | No usable route | Branch is a TODO stub and does nothing |
| VOPM | `.opm` | VOPM voice -> FB-01 | Dedicated VOPM-to-FB-01 mapper |
| Inphonik RYM2612 | `.rym2612` XML | RYM model -> FB-01 | Dedicated conversion function |
| TFM Music Maker | `.tfi`, 42 bytes | Direct single voice | Dedicated TFI-to-FB-01 mapper |
| VGM Music Maker | `.vgi`, 43 bytes | Direct single voice | Dedicated VGI-to-FB-01 mapper |
| Bohm/Orla DSE 12/24 | Bohm/Orla SysEx | Direct conversion to FB-01 | Explicitly marked experimental |
| Bohm 4x9 | Bohm SysEx | Direct conversion to FB-01 | Explicitly marked experimental |
| Yamaha TX81Z/DX11/DX21/DX100/V50 | Native 4OP SysEx and raw voice data | Parse to shared 4OP voice, then 4OP -> FB-01 | Indirect; conversion is approximate |
| MidiQuest TX81Z | `.sql` LIST container | Extract TX81Z voices, then 4OP -> FB-01 | TX81Z-specific SQL recognizer |
| Bowker/Henderson/Michelson TX81Z/DX11 librarian | `.pat` | Parse to shared 4OP voice, then FB-01 | Dedicated PAT recognizer |
| Musicode V50 Voice Development System | `.vlb` / documented VBL family | Extract V50 voices, then FB-01 | Model-specific fixed offsets |
| Voyetra SIDEMAN/PATCHMASTER TX81Z | `.b15` | Extract TX81Z voices, then FB-01 | Dedicated container layout |
| X-OR V50 | `.v5b` | Extract V50 voices, then FB-01 | Size/signature-specific |
| X-OR TX81Z | `.txz` | Extract TX81Z voices, then FB-01 | Size-specific |
| V50 internal disk formats | `.Ixx` / `.Vxx`-style files | Extract VMM voices, then FB-01 | Fixed offsets and voice-byte adjustment |
| V50 YS MCD32 disk | 32 KiB disk image | Extract VMM voices, then FB-01 | Signature-specific |
| M. Gregory TX81Z Programmer | `.tx8` | Extract TX81Z voices, then FB-01 | Dedicated file header and record stride |
| Emagic SoundDiver TX81Z | `.lib` | Extract VMM voices, then FB-01 | SoundDiver library recognizer |
| Opcode Galaxy TX81Z | Galaxy bank / voice data | Extract VMM voices, then FB-01 | Signature/offset-specific |
| Synthworks 4OP | `.bnk` / `.snd` | Decode to shared 4OP voice, then FB-01 | Separate bank and single-voice paths |
| Atari PSSED PSS-480/780 | `.lib` | Convert PSS to 4OP, then FB-01 | Experimental 2OP-to-4OP mapping |
| CX5M YRM305 | `.d21` | Decode DX21 voices, then FB-01 | Fixed 73-byte record extraction |
| Reface DX | Reface DX SysEx | Decode to shared 4OP voice, then FB-01 | Indirect, approximate |
| Korg DS8 / 707 / Z3 | Korg bank/voice formats | Decode to shared 4OP voice, then FB-01 | Some branches explicitly experimental |
| Elka EK44 / EM44 | Elka SysEx | Decode to shared 4OP voice, then FB-01 | Import support marked experimental in the change log |
| JSynthLib | `.patchlib.xml` | Decode embedded SysEx, then detect/convert | Depends on embedded patch format |
| Cassette-interface data | WAV/CAS and supported cassette dumps | Decode to shared 4OP voice, then FB-01 | Some paths rely on external WAV/CAS tools |
| Dr.T FourOp de Luxe / raw | Raw headerless 4OP SysEx | Parse to shared 4OP voice, then FB-01 | Depends on recognizable/raw layout |
| Bryan Sutula / AudioGrill voice archives | Archive-specific files | Decode to shared 4OP voice, then FB-01 | Archive signatures and fixed offsets |

## Practical priority

1. Implement and test the native FB-01 voice/bank/SysEx layer.
2. Add the direct FB-01 source formats: Voyetra .b16, Caged Artist .fb1, Dr.T/raw .fb1, Synthworks .fbd, CX5M .vog, VOPM .opm, TFI, VGI, and RYM2612 XML.
3. Add 4OP-to-FB-01 as a separate conversion stage, then reuse the already-supported TXconvert source adapters where the existing MDX Tool has equivalent import support.
4. Treat the Frederic Meslin .fbv path as unsupported until its TODO is implemented from independently verified format information.
5. Mark experimental imports and lossy conversions in output manifests. Never report them as lossless imports.

## Source files inspected

- `DXconvert-3.2.4/DXconvert/TXC.py`
- `DXconvert-3.2.4/DXconvert/fb01.py`
- `DXconvert-3.2.4/DXconvert/fourop.py`
- Same modules in `DXconvert-3.2.5beta.zip`
- `FORMATS.txt`, `README.txt`, and `CHANGES.txt` in both packages
