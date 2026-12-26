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
