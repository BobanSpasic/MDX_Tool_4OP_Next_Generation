# Testing strategy

## Initial automated tests

Compile and run `tests/test_scanner.lpr`. It covers a valid frame, offsets, lengths, 7-bit payload validation and range-boundary checks.

## Required regression matrix

### Generic SysEx
* no SysEx data;
* one valid frame;
* several concatenated frames;
* unterminated frame;
* invalid high-bit payload byte;
* a one-byte stream containing only F0;
* nested-looking F0 bytes inside a frame;
* exact-boundary and truncated frames.

### Container structures
* valid IFF FORM with even and odd chunk sizes;
* nested LIST/FORM;
* valid RIFF little-endian chunk sizes;
* chunk length extending past parent;
* integer-overflow-sized lengths;
* truncated header and missing pad byte;
* marker strings inside ordinary binary payload;
* unknown chunk IDs;
* truncated roots and child chunks whose declared sizes exceed their parent boundary.

### Yamaha 4OP (planned fixtures)

Keep transport, structural and semantic parameter-range validation separate. Until a model-specific range table has a documented manual/page source, test that the validator refuses to apply another model's limits; do not invent legal ranges. See [the parameter-range audit](../research/YAMAHA_PARAMETER_RANGE_AUDIT.md).
* VCED and VMEM known-good dumps;
* all supported extension combinations by model;
* checksum mismatch;
* invalid 7-bit data;
* legal and illegal parameter values;
* truncated at every byte boundary;
* multiple concatenated messages;
* round-trip encode/decode byte equivalence;
* repair idempotence and complete repair log.

### MidiQuest (required real-world fixtures)
Use at least one untouched container from each available old and new MidiQuest generation, with version/instrument metadata. Compare extracted SysEx against the corresponding standalone export when available. Never declare a version supported solely because a marker string was found.


### Archive extraction safety
* ZIP traversal paths, empty path components, symbolic links and duplicate normalized entry names are rejected before extraction.
* SQZ member names are checked for absolute paths, traversal components and duplicates.
* Recursive directory scans do not follow symbolic links.

## Additional core coverage

* Yamaha 4OP voice records: packed record sizes, VMEM byte-for-byte round-trip, model-specific extension emission and extension checksums.
* Yamaha 4OP banks: exact 4096-byte boundary, non-7-bit payload rejection, channel encoding, bulk SysEx checksum and reload.
* Yamaha repair: checksum-only correction, unchanged surrounding bytes, post-repair validation and refusal of malformed frames.
* V50 normalization: range clamping, no modification of the non-transmitted operator-switch byte, and explicit preservation of DELAY/EFEDS data.
* SHA-256: standard empty-string and `abc` test vectors, plus stream-position preservation.
* Standard MIDI Files: format/header parsing, embedded SysEx extraction, wrapper-offset detection and malformed track-size rejection.
* Universal MIDI SysEx extractor: SMF formats 0/1/2, multiple tracks, multiple F7 continuation fragments, standalone F7 escape events, non-Yamaha universal SysEx, partial-message retention, manifest references, overwrite protection and RIFF/RMID-wrapped input.
