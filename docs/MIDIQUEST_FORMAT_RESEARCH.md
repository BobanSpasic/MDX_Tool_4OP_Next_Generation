# MidiQuest container research log

## Known starting point

The predecessor's MidiQuest routine searched for ASCII `BODY` and `FORM` markers, then looked for Yamaha `F0 43` data or copied a fixed 93-byte region from a hard-coded offset. That is useful historical evidence for one observed layout, but it is not a safe general parser:
* a marker can occur inside arbitrary payload data;
* FORM/BODY nesting and declared lengths were not validated;
* the fixed offset and fixed payload length are Yamaha VCED assumptions;
* only Yamaha 4OP data was recognized;
* the code could not preserve or describe unknown records.

The new extractor replaces those assumptions with bounded chunk parsing and a separate generic SysEx scan.

## Version/layout identification

No version number is inferred from a chunk signature alone. The manifest records signatures and structural evidence. A named MidiQuest version handler should be added only when multiple known samples establish its layout.

For each sample, capture:
* original filename and byte length;
* MidiQuest version/build and host OS, if known;
* instrument/module name and export action used;
* chunk tree, offsets, lengths and unknown regions;
* embedded SysEx frame offsets and lengths;
* a cryptographic hash of the original sample (planned);
* whether extracted data matches a separately exported MIDI/SysEx file.

## Compatibility policy

Old and new containers are both in scope. The parser should be extensible through handlers and must not reject an otherwise readable file merely because its version is unknown. When no handler matches, raw chunks and generic SysEx candidates are still reported.

## Open research questions

* Which generations use IFF/FORM with nested BODY chunks?
* Are there generations with proprietary headers or non-IFF chunk tables?
* Are records compressed, encrypted, delta encoded or stored as MIDI event streams?
* How are non-SysEx instrument formats represented?
* Does the container store metadata separately from patch payloads?

These questions require actual sample files; no undocumented layout should be invented.


## Findings from Sound Quest's published documentation

The public documentation confirms that "MidiQuest file" is not one single file type. The standard Sound Quest application extensions include `.SQS` Set, `.SQL` Library, `.SQC` Collection, `.SQ9` Studio, `.SQW` Desktop, `.SQZ` instrument module, `.MQR` Remote and `.MQOSC` OSC layout files. Patch/bank components can also use instrument-driver-specific extensions:

* Midi Quest uses native files for different editor/data objects (patches, banks, libraries, sets and collections), and their extensions vary by instrument and object type. A generic extension-based parser is therefore insufficient.
* Sound Quest's native data format stores more than raw SysEx: comments, file-search codes and transmission information are stored with complete MIDI System Exclusive messages.
* Instrument modules use `.sqz` files. Sound Quest describes these as proprietary compressed module files that Midi Quest itself expands and installs. They should be treated as a separate module-package format, not assumed to be patch/bank containers.
* Midi Quest also supports standard MIDIX binary SysEx files (`.syx`) and Standard MIDI Files (`.mid`). These are distinct from its richer native data files.

Sources:
* [Sound Quest — File Conversion Window](https://www.soundquest.org/Help/MidiQuest13/fileconv.htm)
* [Sound Quest — File Menu / Open and native application extensions](https://www.soundquest.org/Help/MidiQuest13/filesmenu-open.htm)
* [Sound Quest — Installing instrument modules (.sqz)](https://www.soundquest.org/Help/MidiQuest13/studio-installinstrdisk.htm)
* [Sound Quest — Importing .syx and .mid files](https://www.soundquest.org/Help/MidiQuest13/studio-importing_syx_and_mid_f.htm)

## Consequences for this extractor

The current generic layer handles raw binary SysEx, Standard MIDI Files, and common IFF/RIFF-style chunk structures. It does not yet decode every native Sound Quest patch/bank/set/library/collection format or the proprietary `.sqz` module compression.

The next reverse-engineering targets should be separate handlers for:
1. Native single-patch and bank data files.
2. Native library and set/collection files, preserving object hierarchy and metadata.
3. Module packages (`.sqz`) only if the user explicitly wants module extraction and supplies samples.

Do not infer the native object type from the extension alone. Record the extension as a clue, inspect signatures and structure, and preserve the original bytes. A handler is "supported" only after it passes round-trip or independently verified extraction tests against real samples from that format generation.


## User-supplied ZIP regression material

The following original archives are committed at the repository root. Their bytes are retained unchanged; SHA-1 values below are Git blob identifiers, not content-format identifiers.

### MidiQuest 6 archive

* File: `DX_MidiQuest6.ZIP`
* Git blob: `a23a8988fceaceb7990e53e04338ccf8319057d9`
* ZIP entries: 24
* Contents include `.SQG` sets, `.VBK` voice banks, `.SQL` libraries, one `.VCE` voice and a `.TXT` file.
* Notable large member: `DX/DX7.SQL` (2,780,796 bytes uncompressed).
* Other named members include TXROMA/TXROMB and TXSET set files. Extensions are recorded as evidence only; the extractor must inspect payloads rather than infer their internal layout.

### MidiQuest 12.2 instrument-module archive

* File: `MidiQuest12.2DB.zip`
* Git blob: `ca96e42437ea310e77f26d00c1fa6433ec53d918`
* ZIP entries: 4
* Members: `Yamaha DX100.sqz`, `Yamaha DX11.sqz`, `Yamaha TX81Z.sqz`, `Yamaha V50.sqz`.
* Each member is approximately 791 KB after ZIP decompression. This does not establish that the proprietary module payload itself is uncompressed or directly parseable.

### ZIP tooling added

The extractor now has separate `--zip-list` and `--zip-extract` commands backed by Free Pascal FCL's `Zipper` unit. The list operation reports member names, sizes, compression methods and CRC-32 values. Extraction rejects absolute/traversal paths and symbolic links before writing members beneath the selected output directory.

This layer only removes the outer ZIP wrapper. It does not claim to decode MidiQuest native formats or the internal `.SQZ` module representation. After extraction, each member can be passed to the normal forensic scanner. The next reverse-engineering step is to compare the resulting raw member signatures, chunk trees and SysEx candidates across MidiQuest generations.
