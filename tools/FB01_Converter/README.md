# FB01 Converter

A separate command-line application for conversion **to and from Yamaha FB-01**, plus an optional TXconvert-backed source-to-4OP import mode used by MDX4OP. It is intentionally isolated from the MDX4OP Pascal application and does not link to MDX4OP core units.

## Engine and licence boundary

The conversion engine is the unmodified TXconvert program from the checked-in DXconvert archives in `research/`. TXconvert is licensed under GNU GPL version 3 (or later). The wrapper launches `txconvert.py` as a separate process; it does not import the GPL modules into MDX4OP.

- Default engine: DXconvert/TXconvert 3.2.5 beta.
- Stable alternative: DXconvert/TXconvert 3.2.4.
- Python 3 is required.
- The first run safely extracts the selected archive into the user's cache directory. Later runs reuse the extracted copy.
- The original upstream licence and notices remain in the archive; do not remove them if redistributing the engine separately.

This separation is deliberate: the existing MDX4OP components include LGPL-2-only code, so GPL-3 conversion logic must not be linked into that application without a separate licensing decision.

## Usage

From the repository root:

```text
python3 tools/FB01_Converter/fb01_converter.py to-fb01 <source-file> <output-file>
python3 tools/FB01_Converter/fb01_converter.py from-fb01 <fb01-source> <output-file>
python3 tools/FB01_Converter/fb01_converter.py to-4op <source-file> <output-file>
```

Examples:

```text
# Convert a TX81Z/4OP voice or bank to FB-01 SysEx
python3 tools/FB01_Converter/fb01_converter.py to-fb01 bank.syx converted-fb01.syx

# Convert an FB-01 bank to TX81Z 4OP SysEx
python3 tools/FB01_Converter/fb01_converter.py from-fb01 fb01-bank.syx converted-tx81z.syx

# Export raw FB-01 voice records
python3 tools/FB01_Converter/fb01_converter.py to-fb01 source.tfi converted.fb1

# Convert any TXconvert-supported source to 4OP SysEx
python3 tools/FB01_Converter/fb01_converter.py to-4op source.vgi converted.syx --target-model tx81z

# Select the stable engine and validate incoming SysEx checksums
python3 tools/FB01_Converter/fb01_converter.py --engine stable --check to-fb01 source.syx output.syx
```

Options:
- `--engine beta|stable`: select the TXconvert release (default: beta).
- `--target-model tx81z|dx21|dx11|v50`: 4OP target for `from-fb01` and `to-4op` (default: TX81Z).
- `--channel 1..16`: MIDI channel written into generated SysEx.
- `--check`: validate incoming Yamaha SysEx checksums.
- `--split`: write separate patch files; default is one combined output file.
- `--offset N`: pass a TXconvert input offset.

The wrapper passes source-format selection and conversion to TXconvert. Therefore the full set of TXconvert importers is available in this separate FB-01 workflow, including TFI/VGI, VOPM, native FB-01, Voyetra, Synthworks, CX5M VOG, RYM2612 XML, and supported Yamaha 4OP sources. TXconvert's own format detection and warnings remain authoritative.

## Conversion quality

FB-01 and Yamaha TX81Z/DX11 are different parameter models. Cross-model conversion is necessarily approximate: frequency ratios, output levels, scaling, controller assignments, LFO settings, transpose and names may be quantized, remapped or lost. The beta and stable engine versions differ in some conversion curves. Keep original files and compare the result on hardware before treating a conversion as a faithful reproduction.

## Current scope

This wrapper provides a reproducible, separate entry point around TXconvert. MDX4OP's --import-txconvert command launches its to-4op mode as a separate process; no GPL modules are linked into the Pascal executable. This is not a new Pascal reimplementation of the FB-01 engine. Native FB-01 raw voice records are 64 bytes, with 48 voices per bank; the TXconvert engine handles FB-01 SysEx framing, nibble packing and checksums.

MDX4OP's own `--import-tx` command remains focused on directly extractable Yamaha 4OP records. It does not call this GPL-3 tool as a hidden dependency.
