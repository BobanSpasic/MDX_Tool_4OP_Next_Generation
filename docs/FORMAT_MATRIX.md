# Format support matrix

| Format / structure | Current status | Notes |
|---|---|---|
| Raw MIDIX / .syx binary | Supported for extraction | Raw F0 ... F7 frames; no manufacturer filter. |
| Standard MIDI File .mid / .midi | Supported for extraction | Bounded MThd / MTrk event parsing; SysEx events are extracted by declared event lengths. |
| IFF FORM / LIST / CAT | Structural scan | Big-endian chunk sizes, nested chunks, and both padded and observed unpadded odd-length legacy records. |
| RIFF | Structural scan | Little-endian chunk sizes. |
| RIFX | Structural scan | Big-endian RIFF-style chunk sizes. |
| Opaque wrappers containing FORM, RIFF, RIFX or BODY markers | Heuristic candidate scan | Candidate is reported with a warning; not treated as a confirmed MidiQuest version. |
| Generic FORM BANK metadata profiling | Read-only metadata fingerprinting | `--form-bank-profile` reports immediate child IDs, offsets, lengths, bounded SHA-256 fingerprints, first/last bytes and printable ASCII runs. It does not assign field meanings. CI publishes per-file profiles for the supplied 20 MidiQuest 6 bank-like files. |
| Generic FORM BANK cross-file payload comparison | Read-only corpus comparison | `--form-bank-compare` recursively groups extracted `*.payload.bin` files by child ID and exact length, reports singleton size cohorts, invariant/variable byte positions and every exact duplicate pair after direct byte comparison. Per-payload size limit is 16 MiB; skipped files are reported. CI stores the full comparison report for the supplied 20-file corpus. |\n| Sound Quest native patch / bank / library / set / collection files (.SQL, .SQC, .SQS and driver-specific component extensions) | Generic FORM BANK record extraction; SQLB library extraction for supplied MidiQuest 6 sample | `--form-bank-extract` exports complete FORM BANK records and each immediate child chunk from any structurally scanned input, without requiring LIST SQLB. In the supplied MidiQuest 6 corpus, all 20 `.VBK`, `.VCE` and `.SQG` samples yielded one FORM BANK record. The 14 `.SQG` files are each a LIST wrapper around one FORM BANK; all 20 bank-like samples (14 `.SQG`, five `.VBK`, one `.VCE`) were extracted and byte-compared against their source ranges. Sixteen BODY chunks contain a complete 4,104-byte SysEx frame; four contain non-frame data and remain opaque. `--sqlb-extract` additionally handles the observed LIST SQLB library directory, preserving PROP chunks, all 5,697 FORM BANK records and direct BODY payloads, with forensic BODY analysis. Metadata and non-SysEx BODY semantics remain undecoded. |
| Sound Quest Studio / Desktop / Remote / OSC files (.SQ9, .SQW, .MQR, .MQOSC) | Not yet decoded | These are application-state/layout formats, not assumed to be voice containers. |
| Sound Quest instrument modules (.SQZ) | Outer package extraction supported for the four supplied MidiQuest 12.2 samples | Verified SQZ header/member table and gzip payloads; 183 members per sample. |
| MidiQuest driver/editor resources (MQTMGLBL .SQT) | Header and record-directory inspection | Reports header length/version, typed record IDs/sizes and opaque tail; payload semantics not decoded. |
| SysXMap descriptors (FORM SYSX / DESC) | Structural and DATA-record inspection | Parses DESC record count, 20-byte opaque DATA header, selector count/table, length-prefixed SysEx template and trailing metadata. Selector values are reported as raw 16.16-style fixed-point candidates; their meaning is not yet confirmed. |
| SQD3 string/layout resources (FORM SQD3) | Structural chunk inspection | Recognizes STRG/ITXT/BDAT/BORD/IDAT/IMAG/EDAT/EDIT/GADG/XTRA/WNDO/MACR/BMAP chunks; payload semantics not decoded. |
| SYN9 instrument channel resources (FORM SYN9) | Structural chunk inspection | Recognizes CHNL/SHDR/FILE/TRAN/RECV and optional AUDI/XTRA records; exposes CHNL bytes and FILE resource name; SHDR/TRAN/RECV/AUDI payloads remain opaque. |
| ZIP archives containing MidiQuest material | Listing and extraction supported | FCL Zipper, path-traversal and symbolic-link checks; original archive retained. |
| Yamaha 4OP VCED / VMEM | Framing and checksum supported | VCED payload length 93; VMEM bank payload length 4096. |
| Yamaha universal extension blocks | Identifier and framing supported | ACED/ACED2/ACED3, PCED/PCED2, PMEM/PMEM2 and microtuning IDs are identified; performance/microtuning payloads are not yet decoded. Unknown IDs are preserved/reported. |
| Yamaha model parameter ranges | V50 only at present | TX81Z/DX11/DX21 range profiles still require model-specific validation tables. |

"Supported" means the format has a parser and regression tests for the implemented structure. It does not imply that every possible vendor extension or version is understood.
