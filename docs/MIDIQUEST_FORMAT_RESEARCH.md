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

The current layer handles raw binary SysEx, Standard MIDI Files, common IFF/RIFF-style structures, the outer `.SQZ` package format in the four supplied samples, and initial structural inspection of two embedded driver-resource formats. It does not yet decode every native Sound Quest patch/bank/set/library/collection format or the semantic contents of instrument driver resources.

The next reverse-engineering targets should be separate handlers for:
1. Native single-patch and bank data files.
2. Native library and set/collection files, preserving object hierarchy and metadata.
3. Embedded instrument driver resources (`MQTMGLBL`, `SYSXDESC`, `SQD3`) and model-specific SysEx maps, preserving unknown fields.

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


## Direct inspection of the supplied MidiQuest 6 and 12.2 payloads

The outer ZIPs have now been expanded in CI and their member bytes inspected. This is the first point at which the internal file layouts have been verified against the user's samples.

### MidiQuest 6 native objects

The supplied `.VBK`, `.VCE`, `.SQG` and `.SQL` files use bounded IFF-style `FORM` / `LIST` structures with big-endian chunk sizes:

* `.VBK` and `.VCE` samples have a top-level `FORM BANK`, followed by `SHDR`, `COMM`, `FIND`, `FILE`, `TRAN`, `RECV`, optional `AUDI`, `XTRA` and `BODY` chunks.
* `.SQG` samples use a top-level `LIST` whose list type is four spaces, containing a `FORM BANK`. The bank metadata and body chunks are nested in that form.
* `.SQL` libraries use a top-level `LIST SQLB`, beginning with a `PROP` record and then many `FORM BANK` records. The supplied `DX7.SQL` contains 5,697 bank-form records after its initial properties record. This is a much larger library structure, not a single bank.
* The supplied records demonstrate that some odd-length legacy records are not followed by the optional IFF pad byte. The generic chunk walker now checks which next boundary yields a valid bounded chunk header, and a regression test covers an unpadded odd-length sibling sequence.

These observations establish a concrete, sample-backed structure for the MidiQuest 6 files in this archive. They do not yet establish that every MidiQuest 6 driver or object subtype uses identical chunk contents.

### MidiQuest 12.2 SQZ module packages

All four supplied modules (`Yamaha DX100.sqz`, `Yamaha DX11.sqz`, `Yamaha TX81Z.sqz`, `Yamaha V50.sqz`) have the same verified outer record layout:

1. Four-byte signature `SQZ `.
2. 32-bit little-endian member count (183 in all four samples).
3. For each member: one-byte filename length, that many filename bytes, a 32-bit little-endian compressed-payload length, then exactly that many bytes of gzip data.
4. No trailing bytes after the declared members.

Every one of the 183 gzip payloads in each of the four samples decompressed successfully. The members include an instrument-specific INI file, model images, help text, SysEx maps, and instrument data files. The four packages share most of their members and differ in their instrument-specific INI content. Several embedded files are themselves IFF-style `FORM` records; others have signatures such as `MQTMGLBL` or `SQD3`, and some are resources/images.

The extractor exposes `--sqz-list` and `--sqz-extract`. The decoder validates the declared count and compressed byte boundaries, checks member paths and duplicate names, and delegates gzip decoding to FCL's `TGZFileStream`.

### Embedded driver resources: MQTMGLBL and SysXDesc

Direct inspection of the extracted TX81Z module identifies two useful resource families:

* Files such as `Patch.sqt`, `PERFORM.SQT`, `EFFECT.SQT`, `SYSTEM.SQT` and `MICROKBD.SQT` begin with the eight-byte `MQTMGLBL` signature. At offset 8 they contain a big-endian header-length field (248 in these samples), followed by a little-endian version field (4 in these samples). The typed record directory begins at offset 260. Records use a four-byte ID, a big-endian 32-bit payload length and an opaque payload. The `Patch.sqt` sample contains `CVER`, `TEXT`, `MACR`, `BMAP`, `BLCK` and `CTLS` records. A substantial binary tail remains after these records; the inspector reports it as opaque and preserves it. These `.SQT` files are driver/editor resource definitions, not patch dumps.
* Files named `SysXMap.ID*.bin` use a `FORM SYSX` container, beginning with a `DESC` record followed by one or more `DATA` records. Some DATA payloads contain literal Yamaha SysEx templates. For example, the supplied `SysXMap.ID210.bin` contains three DATA records and three embedded SysEx frames. `SysXMap.ID208.bin` contains one DATA record with a Yamaha `LM  8976PE` template. Several other map files contain `LM  8976PM`, `LM  8073*` or short command templates. The numeric filename IDs are retained as identifiers; their application-level meaning has not yet been mapped.

The CLI now provides `--mq-inspect <driver-resource-file>`. For MQTMGLBL files it reports the header, typed record IDs and lengths, and opaque-tail bounds. For SysXDesc files it reports each DATA record and embedded SysEx frame. This is a structural inspector, not a semantic editor or a complete driver decoder.

### Remaining format work

* Add deeper record parsers for the `SHDR`, `TRAN`, `RECV`, `AUDI` and `XTRA` metadata fields, using multiple samples before assigning semantic names to unknown offsets.
* Extend `SQLB` library traversal and extract all `BODY` payloads as individual SysEx candidates while preserving their record metadata.
* Continue classifying the 183 members of each SQZ package; reverse-engineer `MQTMGLBL` record payloads and the opaque SQT tail; inspect `SQD3` and the instrument-specific INI driver tables.
* Correlate SysXMap numeric IDs with the TX81Z/DX11 driver INIs and identify each SysEx template's request, dump, parameter-change or utility role using Yamaha documentation and cross-model samples.
* Do not assume that all `BODY` records are Yamaha 4OP data. The sample archive includes DX7/TX7 six-operator content as well as TX-family-labelled sets; instrument identity must come from the record metadata and actual payload.

The four SQZ packages also share exactly 182 of their 183 member paths, and those 182 common members have identical SHA-256 content across all four samples. The only package-specific member is the root-level model INI (`Yamaha DX100.ini`, `Yamaha DX11.ini`, `Yamaha TX81Z.ini`, or `Yamaha V50.ini`). These INI files describe different driver sets: 4 drivers for DX100, 13 for DX11, 10 for TX81Z, and 19 for V50. For example, the DX11 configuration names performance, voice, effect, micro-keyboard, micro-octave, PCT and system drivers; the V50 configuration additionally names rhythm, sequencer and song-related drivers. This is package configuration metadata, not a statement that all those files have been reverse-engineered.

### SQD3 string/layout resources

Three of the .SQT-named resources are not MQTMGLBL files. They are FORM SQD3 resources, including MicroKbd.v7.sqt, MicroOct.v7.sqt and PCTV50.SQT. Their chunk sequence includes STRG, ITXT, BDAT, BORD, IDAT, IMAG, EDAT, EDIT, GADG, XTRA, WNDO, MACR and BMAP. The chunk boundaries are structurally valid in all three supplied samples. The payloads are still treated as opaque; these appear to be serialized UI/string/layout resources rather than patch data.

### Resource inventory across the four instrument modules

The four model modules each contain 183 files. Their shared TX81Z resource directory has identical common assets; the package-specific root INI selects the model's drivers. Each package contains 37 .bin SysXMap resources, 19 .sqt resources (16 MQTMGLBL and 3 SQD3), 8 .bnk resources, 20 .hls help files, 11 .hlt help-text files, 37 PNGs, 7 JPEGs, and platform helper libraries (two Windows DLLs and one macOS dylib). The four .ini files per package consist of the model INI plus shared editor/driver INIs such as Patch.ini, PERFORM.ini and PCTV50.ini.

The SysXMap.ID*.bin inventory contains 37 descriptors: 33 have one or more DATA records and four short descriptors (IDs 5332–5335 in this sample set) contain only their descriptor header. The IDs are preserved literally in the filenames and have not been assigned undocumented semantic meanings.

### SYN9 instrument channel resources

A further 44 files in the shared resource directory are FORM SYN9 resources. They begin with a CHNL record and generally contain SHDR, FILE, TRAN and RECV records, with optional AUDI records and model-specific variations. Example resources include VOICE, VOICE.BNK, PERFORM, EFFECT, SYSTEM, MICRO.KBD, MICRO.OCT, PCT, RHYTHM and V50 sequencer/song drivers. The common SHDR record is 370 bytes in the observed samples. TRAN and RECV payloads are binary and do not appear as plain-text SysEx; no decryption or semantic interpretation is claimed. The inspector now reports their bounded chunk structure while retaining all payload bytes unchanged.


### Model INI driver tables: first semantic configuration pass

The four model-root INI files were inspected as configuration tables rather than treated as patch data. Each declares a model name, a shared resource directory (Dir=TX81Z), a NumDrivers count, and indexed IDn driver names. The observed counts are:

| Module | NumDrivers | Driver table |
|---|---:|---|
| Yamaha DX100 | 4 | ID0–ID3 |
| Yamaha DX11 | 13 | ID0–ID12 |
| Yamaha TX81Z | 10 | ID0–ID9 |
| Yamaha V50 | 19 | ID0–ID18 |

The new --mq-ini-inspect <instrument.ini> command reports these fields, each driver name, and the optional InsN and AutoN values. It also scans the original INI text for duplicate IDn keys because a normal INI reader collapses duplicate keys and can silently hide the earlier value.

**Important anomaly in the supplied V50 INI:** ID10 occurs twice:
- line 20: ID10=RHYTHM.SEQ
- line 22: ID10=PCTx11

The table also has ID11=RHYTHM.SYS. The current Free Pascal TMemIniFile reader retained the first ID10 value (RHYTHM.SEQ) in the observed run, while the later PCTx11 entry was hidden from its indexed lookup. Duplicate-key policies can vary between parsers, so the inspector scans the original text and emits the later line number, value and case-insensitive resource-file match. Both names resolve to files in the shared resource directory, but the later PCTx11 entry has no independent index after the duplicate is collapsed. This is a source-data anomaly, not something the extractor should silently repair; the intended driver index for PCTx11 (or whether the duplicate is intentional) needs corroboration from another V50 module/version or Sound Quest evidence.

This establishes the model-to-driver-name inventory, but it does not yet prove the meaning of InsN/AutoN, nor map each IDn to a particular SysXMap numeric ID or a decoded TRAN/RECV command. Those correlations remain open until supported by resource references or independently verified behavior.


### SysXMap DATA records: bounded structural decoding

The extracted MidiQuest 12.2 TX81Z resource directory contains 37 SysXMap.ID*.bin files. Across them, 33 descriptors contain 48 DATA chunks; four descriptors (IDs 5332–5335) contain only a zero-valued DESC count and no DATA records.

Inspection of the 48 records shows a repeatable bounded layout:

1. A 20-byte header whose fields are still opaque and are preserved as raw hex.
2. A two-byte big-endian selector count, followed by two reserved bytes.
3. The declared number of four-byte selector values.
4. A two-byte big-endian SysEx-template length.
5. Exactly that many template bytes.
6. Optional trailing bytes, preserved separately rather than appended to the template.

The selector values commonly appear as big-endian 16.16-style values: for example, 00 01 00 00 is 1.0 and 00 03 00 00 is 3.0. The extractor prints both the raw value and its integer/fractional components. This is a representation hypothesis, not yet a semantic mapping to parameter numbers or offsets.

Observed record populations in the supplied TX81Z resource set:
- 29 records have 16 selectors and a 16-byte template.
- 8 records have 6 selectors and a 6-byte template.
- 4 records have 7 selectors and a 7-byte template plus 7 trailing bytes.
- 4 records have 6 selectors and a 6-byte template plus 6 trailing bytes.
- 1 record has 15 selectors and a 15-byte template plus 7 trailing bytes.
- 1 record has 5 selectors and a 5-byte template plus 7 trailing bytes.
- 1 record has 16 selectors and a 16-byte template beginning with F0 32 rather than the more common F0 43.

The 20-byte header and optional trailing bytes are not decoded. In particular, a template is not assumed to be a complete MIDI SysEx message: some declared templates do not end in F7. The extractor reports the exact template bytes and whether they begin with F0 or end with F7.

The --mq-inspect output now includes each DATA record's header bytes, selector table, template bytes, and trailing metadata. Regression checks cover a three-record descriptor (ID210), a five-record descriptor with trailing metadata (ID235), a descriptor with six-byte trailers (ID238), and an empty descriptor (ID5332). Numeric SysXMap file IDs have not yet been mapped to model commands or driver indices; the INI driver-name table alone is not sufficient evidence for that mapping.


### Literal SysXMap template identifiers and SYN9 payload observations

The inspector now also emits a printable-ASCII view of each bounded SysXMap template, replacing non-printable bytes with dots. This exposes literal Yamaha/Sound Quest identifiers without interpreting the command semantics. Examples present in the supplied corpus include LM  8976PE, LM  8976PM, LM  8976AE, LM  8023AE, LM  8073AE, LM  8073PE, LM  8073RI, LM  8073K0/K1, LM  8073RS, LM  8073S0, LM  8976S0–S5, and LM  MCRTE0/E1. The files also contain shorter Yamaha command templates such as F0 43 03 00 5D F7 and F0 43 04 20 00 F7, plus four PCT-style request templates beginning F0 43 10 75 01. These are literal byte observations; numeric SysXMap IDs are not assigned semantic names by this list.

The 44 SYN9 resources were compared at chunk level. Every file has CHNL (4 bytes), SHDR (370 bytes), and FILE (variable-length filename) chunks. Forty files also have TRAN and RECV chunks; eleven have AUDI. The 44 SHDR payloads are all different despite their common length. Their byte-frequency entropy is approximately 7.13–7.33 bits/byte in this sample, so they do not resemble plain text or an obvious low-entropy table. This does not prove encryption: compression, obfuscation, packed code/data, or a proprietary binary representation remain possible. TRAN and RECV are also binary and vary in length; no reliable plain-text SysEx framing has been identified in them. The current inspector correctly reports their bounded chunk structure without claiming to decode their meaning.


The SYN9 inspector exposes the four CHNL bytes as raw hex and the FILE payload as a printable-ASCII view. It also emits a forensic fingerprint for each SHDR, TRAN, RECV, AUDI and XTRA chunk: bounded payload length, distinct byte-value count, byte-frequency Shannon entropy, and the first 24 payload bytes. This makes it possible to compare opaque chunks across resources without assigning undocumented field meanings. Entropy is descriptive only: high entropy is not proof of encryption, and low entropy is not proof of a particular encoding. The payload remains byte-for-byte opaque to the semantic parser.

### MidiQuest 6 SQLB library extraction

The supplied `DX7.SQL` sample has a top-level `LIST SQLB` container. The library contains a leading library-level `PROP` record followed by 5,697 direct `FORM BANK` records. The existing generic chunk scanner supplies the parent/child hierarchy; the dedicated SQLB handler adds library-specific validation and extraction without reimplementing IFF traversal.

The `--sqlb-extract <library.sql> <output-directory>` command now:

* validates the `LIST SQLB` signature and declared root boundary;
* exports each library-level `PROP` chunk as a complete chunk record;
* exports every complete `FORM BANK` record byte-for-byte under its own bank directory;
* exports each direct child `BODY` payload separately, without changing its bytes;
* records other direct bank child chunks (such as `SHDR`, `COMM`, `FIND`, `FILE`, `TRAN`, `RECV`, `AUDI` and `XTRA`) in a manifest with their original offsets and sizes.

The manifest links each extracted BODY file to its containing bank index. The complete bank record is retained alongside its extracted BODY files, so metadata and any unknown chunks remain recoverable. The handler does not interpret the bank metadata, assume one BODY per bank, or assume BODY contents are SysEx. Those semantic steps require further sample comparison and instrument-specific validation.

Complete `F0...F7` byte-pattern candidates found inside a BODY are now also exported as separate raw `.bin` sidecar files under that bank's `frames/` directory. Each manifest entry records the BODY index, frame index, offset within the BODY, exact frame length, and output path. The extracted frame excludes bytes before its `F0` and after its matching `F7`; the original BODY payload and complete FORM BANK record remain unchanged. These are generic framing candidates, not yet validated patch files or assigned to a particular instrument format.

CI runs the extractor against the supplied DX7.SQL and checks that all 5,697 bank records are preserved and that BODY extraction is non-empty. A synthetic regression fixture verifies multiple BODY chunks in one bank, exact payload bytes, preservation of the complete FORM BANK record and preservation of the PROP record.

#### BODY payload framing classification

SQLB extraction now adds a conservative framing summary for each BODY payload: the number of complete `F0 ... F7` byte frames, how many of those frames contain only seven-bit interior bytes, and the number of unterminated `F0` starts. This is a byte-pattern classifier only. It does not identify a manufacturer, model, message type, patch format, or prove that a BODY without such a frame is invalid. Original BODY files and complete bank records are preserved unchanged.

The SQLB manifest also reports library-wide BODY inventory totals: aggregate payload bytes, minimum and maximum BODY sizes, BODYs with/without complete SysEx-looking frames, complete frame totals, seven-bit complete frame totals, and unterminated `F0` counts. These are descriptive statistics, not a format interpretation. The current scanner intentionally does not label non-SysEx BODY payloads as errors.

The inventory further groups BODY payloads by byte length and detects exact duplicate payloads. A SHA-256 fingerprint and equal byte length are used only as a candidate filter; every reported duplicate is confirmed by comparing the original stream ranges byte-for-byte. The manifest emits `BODY_SIZE` histogram entries, `BODY_DUPLICATE` pair records, and `BodyDuplicatePairs`. This avoids treating a digest match alone as proof of equality and keeps duplicate detection independent of any instrument-specific interpretation.

#### Observed DX7.SQL BODY inventory (CI fixture)

The automated inventory of the supplied DX7.SQL sample reports 5,697 BODY payloads totalling 934,244 bytes. Payload sizes are 163 bytes (64 records) and 164 bytes (5,633 records). The framing classifier found 110 complete `F0 ... F7` frames in 110 BODY payloads; 109 frames had seven-bit interiors. One additional unterminated `F0` start was found. The other 5,587 BODY payloads contained no complete frame according to this simple classifier. Exact byte comparison found one duplicate pair: BODY 0 in bank 366 is byte-identical to BODY 0 in bank 365 (163 bytes). These figures describe this specific sample only; they do not establish the semantic role of BODY or imply that the non-SysEx payloads are malformed.

The SQLB BODY inventory now also checks relationships between payloads whose lengths differ by exactly one byte. It reports exact prefix and suffix matches, including the two BODY records of 163 bytes that are exact prefixes of corresponding 164-byte records in the synthetic regression fixture. This is a structural comparison only: the extra byte is not yet interpreted as a terminator, checksum, flag, or data field. For the DX7.SQL sample, the resulting counts are emitted by CI and must be reviewed before drawing conclusions about the observed 163/164-byte classes.

#### BODY boundary-byte distributions

The SQLB manifest now emits first-byte and last-byte histograms separately for each BODY payload length. These counts provide a compact way to compare record framing across size classes (including the observed 163-byte and 164-byte groups) without assuming that a particular byte is a header, terminator, checksum, or padding. Empty BODY records are omitted from these histograms because they have no first or last byte. The synthetic regression fixture checks that the two three-byte SysEx-shaped payloads contribute to the expected first/last-byte bins, and that the four-byte extension ending in 00 is counted in the 164-byte-equivalent size bin.

#### BODY byte-position variability

The SQLB inventory now compares byte values at each offset within each equal-length BODY cohort. For each supported size class (currently bounded to payloads up to 4,096 bytes), the manifest reports the number of records, the number of invariant positions (one observed value across the cohort), and the number of variable positions (multiple observed values). Variable offsets are listed with their distinct observed byte values; invariant offsets are also listed with their single observed value. This is a corpus-level comparison, not a field decoder: an invariant byte may be a constant, a coincidental property of the sample, or part of a larger encoded structure. The analysis is bounded so unusually large arbitrary BODY payloads do not cause unbounded memory allocation; their raw extraction and other inventory reporting are unaffected.

The synthetic regression fixture includes three 3-byte records with two distinct values at offset 1 and invariant values at offsets 0 and 2. The test checks the summary, variable values, and fixed values. CI also prints the position reports and boundary histograms from the supplied DX7.SQL fixture for direct inspection.

#### Observed DX7.SQL BODY boundary and position statistics

The first/last-byte histograms from the supplied DX7.SQL fixture show:

| Boundary byte | 163-byte BODYs (64 records) | 164-byte BODYs (5,633 records) |
|---|---:|---:|
| First byte 00 | 60 | 5,527 |
| First byte F0 | 4 | 106 |
| Last byte 00 | 60 | 5,633 |
| Last byte F7 | 4 | 0 |

The byte-position comparison reports two invariant positions in each length cohort. For 163-byte records, offsets 3 and 118 are always 00; for 164-byte records, offsets 3 and 163 are always 00. All other positions vary somewhere within their respective cohort. This is a description of the 64 and 5,633 records in this one library, not evidence that these offsets have the same meaning in another instrument's data or another MidiQuest generation.

The combination of 106 164-byte records beginning with F0 and all 164-byte records ending in 00 is particularly worth examining alongside the 110 complete SysEx-looking frames found by the independent byte-pattern scan. The boundary histograms alone do not show where the F7 occurs inside those records; the next analysis should record the last F7 offset and number of bytes following it before assigning any role to the final zero.

#### Final SysEx terminator position and post-frame bytes

The new frame-boundary scan confirms the exact relationship for all 110 BODY payloads containing a complete SysEx-looking frame in this DX7.SQL sample:

* 106 records are 164 bytes long. Their last complete F7 is always at offset 162, followed by exactly one byte. The boundary histogram establishes that byte at offset 163 is 00.
* 4 records are 163 bytes long. Their last complete F7 is at offset 162, with no bytes following it.
* The aggregate trailing-byte histogram is therefore 106 records with one byte after the last F7 (164-byte cohort), and 4 records with no bytes after the last F7 (163-byte cohort).

The extractor now writes all 110 complete frame candidates as separate sidecar files. CI confirms exactly 110 files, each 163 bytes long. Thus, for the 106 records stored in 164-byte BODY chunks, the exported frame is 163 bytes and the remaining BODY byte is the trailing 00; the other four frame-containing BODY chunks are exactly the 163-byte frame with no suffix. The original 163- or 164-byte BODY payload remains preserved alongside each sidecar.

This establishes that the extra byte in those 106 SysEx-containing 164-byte BODYs is physically after the complete F7 terminator, and that it is 00 in the supplied sample. It is stronger evidence than a length-only comparison, but still does not establish whether Sound Quest treats it as a record terminator, padding, a field, or a serialization artifact. The other 5,527 164-byte BODYs do not contain a complete F0...F7 frame according to the current byte-pattern classifier; their final 00 must not be assigned the same meaning without additional evidence.

The 14 exact 163-byte-to-164-byte prefix pairs reported by the separate length-comparison pass do not overlap any of these 110 frame-containing BODY records. Thus, the 14 prefix relationships and the 106 frame records with a post-F7 zero are distinct observations in this sample; they should not be combined into a single inferred record rule.

#### One-byte relationship in the DX7.SQL BODY records

The 5,697-record DX7.SQL inventory contains 14 exact prefix relationships between 163-byte and 164-byte BODY payloads; no corresponding suffix relationships were found. In every one of the 14 cases, the 164-byte record consists of the complete 163-byte record followed by `00`. The matched bank pairs (shorter 163-byte record → longer 164-byte record) are: 131→85, 212→183, 538→523, 1594→1473, 1593→1476, 5656→2320, 5662→2391, 5661→2654, 5666→3862, 5670→3871, 5669→3880, 5665→3881, 5664→4424, and 5654→4582 (all BODY index 0). This is evidence for an optional trailing zero in these particular records, but it does not establish whether the byte is padding, a terminator, a field, or a serialization artifact. The remaining 163/164-byte records do not have this exact one-byte relationship.


## Generic FORM BANK extraction layer

A separate `--form-bank-extract <input-file> <output-directory>` command has been added alongside the SQLB-specific library handler. It searches the generic scanner's bounded chunk tree for `FORM` records whose four-byte form type is `BANK`. It does not require a top-level `LIST SQLB` wrapper, so the same extraction path can be used on standalone bank-like files and on bank records embedded in other scanned containers.

For each detected record, the command exports:
* `bank_record.form` — the complete FORM record (header, form type and all declared contents), copied byte-for-byte;
* `chunks/` — each immediate child chunk as a separate file, including its original eight-byte chunk header and payload;
* `payloads/` — each immediate child payload copied separately without the eight-byte chunk header;
* `form_bank_manifest.txt` — original offsets, declared sizes, parent indexes, child IDs and output paths.

This is a structural extraction layer, not a semantic decoder. Child chunks are not assumed to be BODY, SysEx, voice data, or any particular instrument's patch format. The original FORM record remains the authoritative preserved copy; separately exported children are convenience views. The SQLB handler remains distinct because it understands the observed LIST SQLB library root, exports PROP records and BODY payloads, and performs the BODY-specific inventory and frame-candidate analysis.

A synthetic regression fixture builds a FORM BANK with a BODY child and checks the exported record length plus exact child header/payload bytes. CI also invokes this generic command on the supplied MidiQuest 6 `.VBK`, `.VCE` and `.SQG` files to ensure those real samples pass through the same bounded scanner/extractor without relying on their filename extensions. The real-file smoke test verifies successful manifest creation; it does not yet assert that every file contains a FORM BANK or claim that the resulting child payloads have been semantically understood.


## MidiQuest 6 `.SQG` set-file survey

The supplied MidiQuest 6 ZIP contains 14 `.SQG` files under the DX folder. The generic chunk inventory finds the same outer shape in all 14 samples:

* A file-level `LIST` chunk at offset 0, whose four-byte list type is four spaces (`20 20 20 20`).
* One nested `FORM` record, whose form type is `BANK`.
* Nine direct child chunks inside that `FORM BANK`: `SHDR`, `COMM`, `FIND`, `FILE`, `TRAN`, `RECV`, `AUDI`, `XTRA` and `BODY`.

This means the observed `.SQG` examples are not a wholly separate opaque set container: structurally, each is a `LIST` wrapper around one `FORM BANK`. The generic `--form-bank-extract` handler can therefore preserve and export the bank record without a separate SQG-specific binary parser. This is only a statement about these 14 supplied files; it does not establish the meaning of the blank LIST type or all possible `.SQG` revisions.

Thirteen files are 4,972 bytes and share the same child chunk sizes: `SHDR=262`, `COMM=128`, `FIND=128`, `FILE=64`, `TRAN=94`, `RECV=22`, `AUDI=50`, `XTRA=24`, `BODY=4104`. `DX-1.SQG` is 5,196 bytes and differs in several metadata chunk lengths: `SHDR=286`, `COMM=256`, `FIND=256`, `FILE=8`; the other five chunk sizes remain as in the 13-file group. All 14 BODY payloads are 4,104 bytes and have distinct SHA-256 fingerprints in this sample set. No BODY payloads are therefore exact duplicates within these 14 files, although the fingerprints alone are not a semantic comparison.

CI now publishes both the chunk inventories and the generic FORM BANK extraction outputs for these supplied files. The inventory exposes offsets and lengths; the extraction artifact preserves each full `FORM BANK` record and the individual child chunks and headerless payload sidecars. The full chunk files retain their original headers; payload sidecars are convenience copies of the declared payload ranges. Payload semantics remain open: in particular, `BODY` is not yet assumed to be raw SysEx or a fixed number of voices, and `SHDR`/`COMM`/`FIND`/`FILE` have not been decoded.


### `.SQG` BODY payload observations

Inspecting the 14 raw `BODY` payloads adds an important distinction that the chunk inventory alone cannot show:

* Thirteen files contain one complete 4,104-byte SysEx-looking frame. Each begins `F0 43 xx 09 20 00`, contains 4,096 seven-bit data bytes, one checksum byte and a final `F7`. For all 13 samples, the Yamaha-style 7-bit checksum calculation over those 4,096 data bytes matches the stored checksum byte. The third header byte is `00` in 12 files and `02` in `DXSQUEST.SQG`.
* `DX-1.SQG` is different. Its 4,104-byte BODY does not begin with `F0` and contains no `F7` terminator. Its first eight bytes are `00 00 00 00 00 00 4F 19`; the remaining 4,096 bytes are seven-bit data and include repeated voice-name-like text. This may be a different representation of the bank body, but the present evidence is not enough to define its internal record layout.

The BODY-specific comparison therefore finds one 4,104-byte SysEx frame in 13 BODY chunks and none in the `DX-1.SQG` BODY. The whole-file scanner also encounters shorter SysEx templates in metadata chunks such as `TRAN`, `RECV` and `AUDI`, so CI deliberately asserts the presence/absence of a 4,104-byte frame rather than asserting the total number of SysEx candidates in each file. This is not a `.SQG` format rule. It is a fixture observation that demonstrates why the extractor must preserve the whole BODY chunk and must not assume every bank body is a SysEx frame. The checksum check was performed as a separate sample-analysis step; it has not been turned into a Yamaha-specific assumption in the generic container parser.


### `.VBK` and `.VCE` samples and cross-file BODY comparison

The same generic scan was run over the five supplied `.VBK` files and the one `.VCE` file. All six are direct top-level `FORM BANK` records. Together with the 14 `.SQG` files, the 20 supplied bank-like files each contain exactly one FORM BANK record, and the extracted full FORM BANK record has been byte-compared against its original source range. Across these 20 records the extractor exports 179 immediate child chunks and 179 corresponding headerless payload sidecars; CI checks both counts.

Three of the five `.VBK` BODY chunks contain a complete 4,104-byte SysEx frame with a valid Yamaha-style checksum. The other two `.VBK` BODY chunks are 4,104 bytes but do not contain an F0...F7 frame; both begin with `00 00 00 00 00 00 48 19`. The single `.VCE` sample has a 164-byte BODY with no complete F0...F7 frame. Together with the 13 framed `.SQG` BODY chunks, this gives 16 files with a 4,104-byte bulk frame and four files with non-frame BODY payloads: `DX-1.SQG`, `DX.VBK`, `DX1.VBK` and `SINGLE~1.VCE`.

The three non-frame 4,104-byte BODYs (`DX-1.SQG`, `DX.VBK`, `DX1.VBK`) begin with an eight-byte prefix followed by 4,096 seven-bit bytes. That shape may be an alternate raw bank representation, but it is not decoded here. The `.VCE` BODY is a different size and likewise remains opaque. The extractor preserves these bodies exactly rather than rejecting them because they do not look like SysEx.


## Generic FORM BANK metadata profiling

A separate read-only command, `--form-bank-profile <input-file>`, now profiles the immediate child payloads of each structurally recognized FORM BANK. For each child it reports:

* chunk ID, source payload offset and declared payload length;
* SHA-256 for payloads up to the default 16 MiB safety limit (larger payloads are explicitly marked as skipped);
* the first and last 16 payload bytes as hexadecimal;
* printable ASCII runs of at least four consecutive bytes, with their byte offsets and lengths.

The profiler does not alter or decode payloads. Printable runs are literal byte observations, not labels or field assignments. Hashes can establish exact payload identity when paired with equal lengths, but do not establish semantic equivalence. The 16 MiB limit prevents unbounded allocation for a single chunk. Larger payloads are not loaded wholesale: only their first/last 16 bytes are read, and both hashing and printable-run scanning are explicitly marked as skipped. The original FORM BANK extractor remains the byte-preserving path for all payload sizes.

CI runs the profiler over the 20 supplied MidiQuest 6 `.VBK`, `.VCE` and `.SQG` samples and publishes one report per source file as the `midiquest6-form-bank-metadata-profiles` artifact. The next analysis step is to compare repeated IDs (especially `SHDR`, `COMM`, `FIND`, `FILE`, `TRAN`, `RECV`, `AUDI` and `XTRA`) across those reports. A repeated offset, byte pattern or printable string is not assigned a meaning until confirmed across independent samples.


### Cross-file metadata and BODY comparison results (supplied 20-file corpus)

The first set of per-file metadata profiles has now been compared across all 20 supplied bank-like files. The results below are fixture-specific and are intentionally recorded as byte-level observations rather than semantic field definitions.

| Child ID | Corpus observation |
|---|---|
| `SHDR` | Present in all 20 files. Thirteen payloads are 262 bytes and seven are 286 bytes. All begin with the ASCII text `Yamaha DX7/TX7`; the common bank samples also contain `Voice Bank` at byte offset 16. The single VCE sample has `Voice` at that position and contains the printable string `DX/Patch.sqt` at offset 136. All 20 SHA-256 values differ, so the remainder is not a single constant header in this corpus. |
| `COMM` | Present in all 20 files. Nineteen payloads are 128 bytes and one is 256 bytes; all 20 payloads are entirely zero-filled in the supplied samples. |
| `FIND` | Present in all 20 files. Nineteen are byte-identical to the corresponding `COMM` payloads. The exception is `SINGLE~1.VCE`: its 128-byte `COMM` remains zero-filled, while `FIND` contains 15 non-zero bytes. |
| `FILE` | Present in all 20 files. The payloads contain printable filename/label-like strings followed by zero padding. Thirteen are 64 bytes and begin with `New`; the remaining seven vary from 8 to 18 bytes and include names such as `DX.VBK`, `DX-Test.VBk`, and `Single Patch.Vce`. These are reported as literal strings only; their role is not yet defined. |
| `TRAN` | Nineteen files have an identical 94-byte payload. `SINGLE~1.VCE` has a distinct 50-byte payload. The 94-byte common payload contains several embedded Yamaha SysEx-looking templates; it is not treated as one complete voice message. |
| `RECV` | Present in all 20 files, always 22 bytes. Eighteen payloads are identical. `DX-TEST.VBK` differs in one visible SysEx template byte (`27` where the common sample has `20`); `SINGLE~1.VCE` has a separate pattern and different trailing bytes. No model meaning is assigned to these differences yet. |
| `AUDI` | Present in 19 files, always 50 bytes, and byte-identical in all 19. It is absent from `SINGLE~1.VCE`. |
| `XTRA` | Present in all 20 files, always 24 bytes. Every payload has a distinct SHA-256 fingerprint. |
| `BODY` | Nineteen payloads are 4,104 bytes and one (`SINGLE~1.VCE`) is 164 bytes. Across all 20, there are 17 distinct payload fingerprints. |

Three pairs of BODY payloads were found to be byte-identical after comparing the extracted payload files directly (not merely comparing hashes):

* `DX.VBK` and `DX1.VBK` — 4,104 bytes each; these are the two matching non-frame BODY payloads with the eight-byte zero-prefixed representation noted above.
* `DXGOWAN.SQG` and `DXGOWAN.VBK` — 4,104 bytes each; both are among the samples containing a complete 4,104-byte Yamaha bulk frame.
* `DXMIKE1.VBK` and `DXMIKES1.SQG` — 4,104 bytes each; both are among the samples containing a complete 4,104-byte Yamaha bulk frame.

The CI workflow now verifies those three pairs with direct `cmp` comparisons. It also verifies that `COMM` and `FIND` are byte-identical in 19 files and intentionally different in the VCE sample. These checks are pinned to the current fixture corpus; they are not generic format rules.

The immediate next reverse-engineering target should be the variable portions of `SHDR` and `XTRA`, followed by the distinct `FIND` payload in the VCE file. The identical `TRAN`/`RECV`/`AUDI` payloads provide stable baselines, but their internal bytes should remain opaque until another independent instrument or version sample demonstrates which values are fields and which are embedded protocol templates.


#### SHDR byte-position stability

A position-by-position comparison of the extracted SHDR payloads gives a useful next step without requiring field guesses. Offsets below are zero-based within the SHDR payload:

* In the 13 records of length 262 bytes, 254 of 262 byte positions are invariant. The only varying offsets are 195–197, 243 and 246–249.
* Among the six 286-byte SHDR records from the DX bank/voice-bank files (excluding the structurally distinct VCE sample), 275 of 286 positions are invariant. The varying offsets are 67, 189, 195–197, 243 and 245–249.
* The 286-byte SHDR in `SINGLE~1.VCE` differs at many additional positions and contains the `DX/Patch.sqt` string. It should be treated as a separate sample subtype until another VCE fixture is available.

This concentration of variation near offsets 195–197 and 243–249 is a promising area for controlled comparison, but the current corpus does not establish whether those bytes are checksums, IDs, counters, flags, or something else. No field names or write behavior have been added to the parser.


#### XTRA byte-position comparison

A position-by-position comparison of the 20 supplied 24-byte XTRA payloads finds 11 invariant positions and 13 variable positions. Every invariant byte is 00, at zero-based offsets 6, 12–15, 17 and 19–23. The variable offsets are 0–5, 7–11, 16 and 18. Every XTRA payload has a distinct SHA-256 value, so none of the 20 complete payloads is byte-identical to another.

This is a useful boundary for future investigation: the corpus has a small fixed zero-filled subset and a larger variable subset, but it does not show whether the variable bytes are identifiers, timestamps, flags, counters, or encoded metadata. No field decoder or rewrite behavior is inferred from these offsets. The generic extractor continues to preserve all 24 bytes unchanged.

#### VCE FIND payload: literal text and sparse offsets

The distinct 128-byte FIND payload in `SINGLE~1.VCE` contains exactly 15 non-zero bytes in this sample. They form three printable ASCII runs:
* offset 0: `Synth` (5 bytes);
* offset 16: `Organ` (5 bytes);
* offset 112: `05666` (5 bytes).

All other bytes in this payload are zero. The corresponding COMM payload is 128 zero bytes, and the other 19 FIND payloads are byte-identical to their respective all-zero COMM payloads. These strings are recorded literally; the current evidence does not establish whether they are search terms, category labels, index values, or another application-level feature. In particular, the final five-digit string is not treated as a numeric ID without corroboration.

#### Metadata template stability and limits

The repeated metadata payloads provide useful comparison baselines but are not necessarily field-only records. In the supplied corpus, the 19 common TRAN payloads (94 bytes) are byte-identical, the 19 AUDI payloads (50 bytes) are byte-identical, and 18 of the 20 RECV payloads (22 bytes) are byte-identical. The two RECV exceptions are retained as separate byte patterns: one differs in the embedded Yamaha-looking template byte noted above, and the VCE sample has its own distinct 22-byte sequence. The VCE TRAN payload is 50 bytes rather than 94 bytes; it should not be compared as though it were merely a truncated common TRAN record.

TRAN, RECV and AUDI contain byte sequences that resemble Yamaha SysEx templates. These are embedded inside fixed-size metadata payloads and must not be mistaken for the bank's BODY data or exported as complete patch dumps without a separate framing and semantic check. The current profile reports their complete raw payloads, hashes, edge bytes and printable runs; it does not parse the internal control structure.

#### Generic corpus comparator implementation and first report

The generic comparator is now implemented as `untMQFormBankCompare.pas` and exposed through:

```text
MidiQuest_Extractor --form-bank-compare <extracted-payload-directory>
```

It recursively discovers `*.payload.bin` files, derives the child chunk ID from the extracted filename, and reports groups by exact child ID and payload length. For every group it lists the source payload members. Repeated groups additionally report byte positions invariant across the cohort, variable positions with their observed byte values, and every exact duplicate pair after direct byte comparison. Singleton ID/length cohorts are also emitted; this is important because a single payload with a different length is still useful corpus evidence. It does not merge different lengths or assign field meanings. Files over the configured 16 MiB per-payload safety limit and unreadable files are listed as skipped rather than loaded.

The first run against the 20 supplied MidiQuest 6 samples covered all 179 extracted payload sidecars. Selected group counts from the corpus are:

| Child ID / payload size | Files | Observation |
|---|---:|---|
| `BODY` / 4,104 bytes | 19 | 135 invariant and 3,969 variable byte positions; three exact duplicate pairs |
| `BODY` / 164 bytes | 1 | Singleton cohort retained in the report; this is the VCE sample |
| `SHDR` / 262 bytes | 13 | 254 invariant and 8 variable positions |
| `SHDR` / 286 bytes | 7 | 222 invariant and 64 variable positions |
| `XTRA` / 24 bytes | 20 | 11 invariant and 13 variable positions |
| `TRAN` / 94 bytes | 19 | All 94 positions invariant |
| `TRAN` / 50 bytes | 1 | Separate VCE singleton cohort |
| `AUDI` / 50 bytes | 19 | All 50 positions invariant |

The three BODY duplicate pairs are the same pairs independently verified with byte-for-byte `cmp` in CI: `DX.VBK` with `DX1.VBK`, `DXGOWAN.SQG` with `DXGOWAN.VBK`, and `DXMIKE1.VBK` with `DXMIKES1.SQG`. The comparator's output is now retained as `comparison_report.txt` inside the `midiquest6-form-bank-extracts` workflow artifact. CI asserts the 4,104-byte and 164-byte BODY cohorts and the three exact duplicate pairs.

These counts are fixture-specific byte-level observations. The comparator automates cohort comparison for future non-Yamaha data, but it is not a semantic decoder and does not define the universal MidiQuest BANK format. The original FORM BANK and payload extraction paths remain byte-preserving.


## Generic directory comparison across MidiQuest corpora

A separate instrument-independent directory comparator is available as:

```text
MidiQuest_Extractor --directory-compare <left-directory> <right-directory>
```

It recursively inventories files with SHA-256 fingerprints and compares relative paths without assuming a particular instrument, extension, or container generation. Same-path files are classified as byte-identical, size-changed, or same-size byte-changed. Files without a same-path counterpart are checked for identical content under another relative path; such matches are reported as rename candidates, not asserted to be semantic renames. Remaining files are listed as left-only or right-only. SHA-256 is used to narrow candidates, and direct byte comparison is required before declaring two files identical. File paths are case-sensitive. Files that cannot be read are listed as skipped.

CI now emits comparison reports in the `midiquest-cross-version-comparison` artifact:
* `midiquest6-vs-12.2-tx81z.txt`: a broad comparison of the supplied MidiQuest 6 DX corpus against the extracted MidiQuest 12.2 TX81Z resource tree. The folder layouts are not assumed to correspond, so unmatched paths are expected and remain visible.
* `mq12-tx81z-vs-dx11.txt`, `mq12-tx81z-vs-dx100.txt`, and `mq12-tx81z-vs-v50.txt`: controlled comparisons of the supplied MidiQuest 12.2 module roots. Each comparison reports 182 byte-identical same-path files under the shared `TX81Z/` resource directory, plus one model-specific root INI on each side. CI asserts these counts for all three modules.

The second comparison is a useful controlled test of the comparator; the first is a cross-generation inventory, not proof that similarly named files have the same role. No fields or file semantics are inferred from byte similarity alone.


### First cross-corpus comparison results

The first CI comparison reports confirm:
* The supplied MidiQuest 6 `DX/` folder has 23 files; the extracted MidiQuest 12.2 TX81Z resource directory has 182. There are no same-relative-path matches and no byte-identical content matches across these two particular directory trees. This is a narrow corpus observation: it does not establish that MidiQuest 6 and MidiQuest 12.2 have no shared internal structures, especially because the compared folders represent different resource collections.
* The MidiQuest 12.2 TX81Z and DX11 module roots each contain 183 files. Exactly 182 files under `TX81Z/` are byte-identical at the same relative paths. The remaining file is the model-specific root INI (`Yamaha TX81Z.ini` versus `Yamaha DX11.ini`). The same 182+1+1 pattern is now checked for DX100 and V50 modules.
* The reports include a SHA-256 line for every readable file. SHA-256 is an index/fingerprint, not a replacement for the byte comparison used to confirm identical content.

These results show that the four supplied MidiQuest 12.2 modules reuse a common 182-file resource tree in this sample set while carrying distinct root INI files. No claim is made that the INI files differ only in a particular field; their content remains available for further structured comparison.

## MidiQuest 12.2 instrument INI comparison

Compare two or more module INIs with:

```text
MidiQuest_Extractor --mq-ini-compare "Yamaha TX81Z.ini" "Yamaha DX11.ini" "Yamaha DX100.ini" "Yamaha V50.ini"
```

The comparison is generic over `[Instrument]` INI sections. It reports setting-level differences, effective `IDn`/`Insn`/`Auton` driver slots, case-insensitive resource-file presence under each configured `Dir`, duplicate source keys, and missing slots within `NumDrivers`. Duplicate entries are retained in the report; the effective setting reflects the last occurrence, matching the INI reader's normal behavior. This is read-only analysis and does not repair the INI.

CI runs this comparison over all four extracted MidiQuest 12.2 module roots and stores `instrument-ini-comparison.txt` in the `midiquest-cross-version-comparison` artifact. The test covers duplicate-key retention, effective-value selection, missing driver slots, setting differences, and resource lookup.

The V50 fixture contains a notable source-file anomaly: `ID10=RHYTHM.SYS` is followed by a second `ID10=PCTx11`, and there is no `ID11` entry even though `NumDrivers=19`. The effective value at slot 10 is therefore `PCTx11`; `RHYTHM.SYS` is retained only as the earlier duplicate occurrence in the raw INI. The likely intended numbering is `ID10=RHYTHM.SYS` and `ID11=PCTx11`, but the tool reports rather than changes this source data. The full comparison report also records resource lookup results and model-specific settings.