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
* unknown chunk IDs.

### Yamaha 4OP (planned fixtures)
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
