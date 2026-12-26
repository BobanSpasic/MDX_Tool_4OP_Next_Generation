# Format support matrix

| Format / structure | Current status | Notes |
|---|---|---|
| Raw MIDIX / .syx binary | Supported for extraction | Raw F0 ... F7 frames; no manufacturer filter. |
| Standard MIDI File .mid / .midi | Supported for extraction | Bounded MThd / MTrk event parsing; SysEx events are extracted by declared event lengths. |
| IFF FORM / LIST / CAT | Structural scan | Big-endian chunk sizes, even-byte padding and nested chunks. |
| RIFF | Structural scan | Little-endian chunk sizes. |
| RIFX | Structural scan | Big-endian RIFF-style chunk sizes. |
| Opaque wrappers containing FORM, RIFF, RIFX or BODY markers | Heuristic candidate scan | Candidate is reported with a warning; not treated as a confirmed MidiQuest version. |
| Sound Quest native patch / bank / library / set / collection files (.SQL, .SQC, .SQS and driver-specific component extensions) | Not yet decoded | Need untouched real samples from each generation. Raw embedded SysEx and recognized chunks are still recovered where possible. |
| Sound Quest Studio / Desktop / Remote / OSC files (.SQ9, .SQW, .MQR, .MQOSC) | Not yet decoded | These are application-state/layout formats, not assumed to be voice containers. |
| Sound Quest instrument modules (.SQZ) | Not yet decoded | Published documentation describes proprietary compression; Midi Quest itself expands and installs these modules. |
| Sound Quest .sqz module packages | Not yet decoded | Published documentation describes proprietary compression. Keep original bytes; do not claim support. |
| Yamaha 4OP VCED / VMEM | Framing and checksum supported | VCED payload length 93; VMEM bank payload length 4096. |
| Yamaha universal extension blocks | Identifier and framing supported | ACED/ACED2/ACED3, PCED/PCED2, PMEM/PMEM2 and microtuning IDs are identified; performance/microtuning payloads are not yet decoded. Unknown IDs are preserved/reported. |
| Yamaha model parameter ranges | V50 only at present | TX81Z/DX11/DX21 range profiles still require model-specific validation tables. |

"Supported" means the format has a parser and regression tests for the implemented structure. It does not imply that every possible vendor extension or version is understood.
