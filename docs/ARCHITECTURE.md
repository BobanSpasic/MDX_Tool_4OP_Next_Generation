# Architecture

## Layers

```
Applications
  MDX4OP_CLI                 MDX4OP_GUI                 MidiQuest_Extractor
       |                         |                             |
       +-------------------------+-----------------------------+
                                 |
                         Shared core units
                    +------------+-------------+
                    |                          |
             SysEx primitives           Container primitives
                    |                          |
          Yamaha 4OP domain layer      MidiQuest format handlers
                    |                          |
          validation / conversion      raw chunk & SysEx extraction
```

## MidiQuest parsing model

The extractor is deliberately instrument-agnostic.

1. Read the file as bytes; never assume a filename extension identifies the format.
2. Probe known container signatures (initially IFF `FORM`, `LIST`, `CAT ` and RIFF `RIFF`).
3. Walk chunks only when their declared sizes fit completely inside the parent boundary. Apply even-byte padding where the container convention requires it.
4. Record unknown chunks without assigning speculative meanings.
5. Independently scan the complete file for standard MIDI SysEx frames (`F0` through the next `F7`). A candidate is emitted only when its boundaries are valid; manufacturer/instrument bytes are not used as extraction filters.
7. Deduplicate extracted frames by source offset, not by content. Identical messages at different offsets may be meaningful and must both be retained.
8. Preserve raw chunks and write a manifest with offsets, lengths, signatures, parent relationships and parser warnings.

The IFF/RIFF walker is a generic structural probe, not proof that every MidiQuest generation uses IFF. Version-specific handlers must be added only after comparison of real sample files.

## Safety invariants

* All offset arithmetic is checked before reading or allocating.
* A malformed child cannot make the parser read outside its parent.
* Unknown records remain available as raw bytes.
* Extraction does not rewrite or repair the source.
* Output filenames are generated from offsets and sequence numbers, not untrusted embedded names.
* Recursive directory scans do not follow symbolic links; ZIP extraction rejects traversal paths, symbolic links and duplicate normalized entry paths.
* Any future repair function must be opt-in and produce a change log.

## Yamaha 4OP domain model

Keep the container parser independent of the Yamaha model. The Yamaha layer will own:
* Yamaha manufacturer/device/message classification.
* VCED, VMEM and extended parameter block layouts.
* Per-model legal ranges, checksum rules and conversions.
* TX81Z, DX11, V50 and other-family profiles.

Do not apply a profile's extension blocks to another model merely because the byte count happens to match. DELAY and EFEDS belong to other Yamaha 4OP-family formats and must not be treated as TX81Z/DX11 voice sections.
