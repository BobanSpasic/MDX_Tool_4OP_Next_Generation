# DXconvert / TXconvert research plan

## Priority questions

1. Which formats can TXconvert import, and what does each importer produce internally?
2. Which importers can be reused as source formats for Yamaha FB-01 output?
3. What is the native FB-01 voice representation and how are voice banks encoded?
4. Which conversion paths are lossless, lossy, or require explicit parameter approximation?
5. How do the stable 3.2.4 and beta 3.2.5 packages differ in these areas?

## Workstreams

### TXconvert import interoperability

Inventory every importer and exporter from both archives. For each format, record:
- file extensions and signatures;
- instrument/application that created the file;
- whether the file stores a single voice, bank, performance, or librarian container;
- parser entry point and normalized internal representation;
- supported target formats;
- handling of names, metadata, performance/global settings, and checksums;
- unsupported fields and lossy transformations.

Prioritize importers that can feed Yamaha 4-operator instruments and FB-01, but retain the full program inventory because TXconvert's broader format support is a core asset.

### Yamaha FB-01 conversion

Treat FB-01 as its own target/source format, not simply another generic 4-op voice. Investigate:
- single-voice and multi-voice/bank SysEx structures;
- voice parameter byte layout, operator ordering, algorithm/feedback representation;
- voice names and bank/program addressing;
- device/channel/header/checksum rules;
- differences between FB-01 and TX81Z/DX11/DX100/V50 parameter models;
- round-trip behavior: FB-01 -> normalized voice -> FB-01;
- cross-conversion: TXconvert source formats -> normalized voice -> FB-01, and FB-01 -> other formats.

The converter must preserve original raw data and report every field that cannot be represented exactly. Do not silently clamp or discard unsupported parameters.

## Validation strategy

- Build a fixture set from known FB-01 SysEx dumps and TXconvert-supported source files.
- For each format, retain original bytes and a SHA-256 digest.
- Test parse/serialize byte identity where the format permits it.
- Test semantic round trips separately from byte identity.
- Compare voice parameter values, names, bank/program locations, and checksum validity.
- Include malformed/truncated files and unknown extension bytes.
- Never infer compatibility solely from a successful file load.

## Licensing

The project currently includes LGPL license texts. DXconvert's own license and notices must be read from each archive before any code is copied or adapted. Initially use the packages as research references; keep any eventual implementation independently structured and document provenance and license obligations.

## Current status

The two archives are checked into this directory. `research/inspect_dxconvert.py` and the dedicated GitHub Actions workflow generate a source inventory from both packages. The inventory is a navigation aid; it is not a substitute for tracing the actual code paths or validating real patch files.
