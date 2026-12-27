# Three-column Lazarus GUI design

The main GUI follows the *Librarian* tab layout in the user's
`BobanSpasic/MiniDexedLibrarian` project. Reuse the proportions and interaction
pattern of its file manager and voice manager; the right-hand bank/performance
workspace is replaced by MDX Tool's structured hex and parameter inspector.

Reference layout:

- File manager: approximately 280 px.
- Voice manager and diagnostics: approximately 384 px.
- Right inspector: takes the remaining width (approximately 811 px at the
  reference project's original window size).
- Resizable vertical splitters between all three columns.
- A horizontal splitter separates the voice list from the diagnostic log and
  another separates the hex view from the parameter tree.

The exact dimensions are initial values, not fixed constraints. The left and
middle columns should behave like the reference Librarian tab when the window
is resized. The diagnostics memo starts at 180 px high.

## 1. File manager — left column

Reproduce the reference project's simple folder/file workflow:

- Top row: editable directory path with a browse button.
- Lower area: file list for the selected directory.
- Single-click selection loads/inspects the file; double-click may open it.
- File list should show supported and unknown files, not hide unknown formats.
- Preserve the selected path and current file when the user changes the middle
  or right pane.

For the first implementation, use standard LCL controls (`TEdit`,
`TButton`, `TListBox`) rather than the reference project's custom
`TECEditBtn` component. This avoids introducing an unrelated package
dependency while preserving the same layout and behaviour.

## 2. Voice manager and diagnostics — middle column

Follow the reference voice manager:

- Upper area: list of voices, performances, banks, parts or records found in
  the selected file.
- Lower area: read-only diagnostic memo at the bottom of the column, matching
  the reference project's list-plus-log arrangement.
- The voice list displays a stable ordinal, type, slot and name when known.
- Selecting a voice updates the right inspector.
- If names cannot be decoded, use a neutral label such as `Voice 01`; do not
  fabricate a patch name.
- If a format is only partially understood, show the recognized records and
  the unparsed remainder in the diagnostic log.

The diagnostic log should report:

- Detected format and confidence/evidence.
- File size and record count.
- Model identification, when supported.
- Header/footer and record offsets and lengths.
- Checksum and 7-bit validation results.
- Truncation, malformed lengths, unsupported chunks and unknown data.
- A clear status: valid, damaged, partially understood, or unknown.

Unsupported data is not automatically damaged. A file can be structurally
valid while containing chunks the current application does not interpret.

## 3. Hex inspector and parameter tree — right column

The right column replaces the reference Librarian's bank/performance slot
workspace.

### Hex view

- Read-only, 16 bytes per row.
- Columns: source offset, 16 hexadecimal byte cells, printable ASCII.
- Scrollable for large bank/SysEx frames.
- Distinguish SysEx header, length/count fields, payload, checksum and footer.
- Within a Yamaha 4OP VMEM payload, use one stable color per parameter group:
  OP4, OP2, OP3, OP1, global, voice name, pitch EG, AMEM and extended/reserved
  data.
- Keep a visible legend. Color is supplementary; group names and byte offsets
  remain visible.
- Selecting a parameter highlights its exact byte range and scrolls the hex
  view to it.
- Selecting a byte also selects the corresponding parameter-tree node when a
  verified mapping exists.

For a raw 128-byte VMEM record there is no SysEx header or footer; do not invent
one. When inspecting a VMEM bank SysEx frame, the frame header, count, checksum
and footer can be shown alongside the selected voice's 128-byte range.

### Parameter tree and verified VMEM layout

The canonical Yamaha 4OP VMEM record is 128 bytes. The operator order follows
the actual VMEM record layout, not a guessed TX81Z panel order:

| Byte range | Group | Verified fields |
|---|---|---|
| 0–9 | OP4 | AR, D1R, D2R, RR, D1L, LS, AME/EBS/KVS, output level, frequency, LS2/RS/DET |
| 10–19 | OP2 | Same 10-byte operator structure |
| 20–29 | OP3 | Same 10-byte operator structure |
| 30–39 | OP1 | Same 10-byte operator structure |
| 40–56 | Global | SY/FBL/ALG, LFO speed/delay, PMD/AMD, PMS/AMS/LFW, transpose, pitch bend, controller and portamento fields |
| 57–66 | Voice name | 10 name bytes |
| 67–72 | Pitch EG | Six pitch-envelope fields |
| 73–83 | AMEM | Operator mode/fixed-range/waveform fields, reverb and foot-controller data |
| 84–127 | Extended | Model-specific extension/effect data and reserved fields; labels follow the V50 VMEM field layout and must not imply every model supports every field |

### VCED source-frame mapping

For a single-voice VCED SysEx file, the inspector shows the original SysEx
frame rather than substituting a synthesized VMEM record. The frame's six-byte
header and final checksum/footer are colored separately; parameter offsets are
relative to the 93-byte VCED payload.

| VCED payload range | Group |
|---|---|
| 0–12 | OP4 |
| 13–25 | OP2 |
| 26–38 | OP3 |
| 39–51 | OP1 |
| 52–76 | Global parameters |
| 77–86 | Voice name |
| 87–92 | Pitch EG |

The VCED tree uses the field order in `T4OP_VCED_Params`. The final
`OPERATOR_ON_OFF` member in the in-memory record is not part of the 93-byte
VCED SysEx payload and is therefore not presented as a source byte. Associated
ACED/ACED2 extension frames are listed in diagnostics. Their raw source frames
are not yet separate inspector records; the GUI must not infer ACED fields from
AMEM bytes in a VMEM record.

The source of these offsets and names is the existing
`T4OP_VMEM_Params`, `T4OP_AVMEM_Params` and
`T4OP_AVMEM3_Params` declarations in `core/unt4OPVoice.pas`.
The tree must use format/model-specific descriptors. Unknown or reserved
bytes remain visible as raw bytes and must not be assigned invented parameter
names.

Each parameter descriptor contains a stable ID, display name, group, byte
offset, byte length and, where applicable, bit offset/length and decoded value.
Packed fields highlight the containing byte and identify the bit range only when that layout is verified. Otherwise, keep the field as one raw-byte node.

## 4. Shared data model

Keep the GUI thin. File readers and format adapters provide a common inspection
result:

- File inspection: format, model, validity, source size and diagnostics.
- Record: stable index, record kind, name, source offset, source length and
  canonical parameter data when decoding succeeds.
- Parameter descriptor: format-specific byte/bit mapping.
- Byte segment: header, length/count, payload group, checksum, footer or
  unknown/reserved.

Adapters should cover raw VMEM/VMM, Yamaha 4OP VCED/VMEM SysEx and the existing
native import formats. Add other formats incrementally; do not duplicate
format parsing in form event handlers.

## 5. Implementation sequence

1. Replace the current button-and-log form with the three-column shell and
   reference-style splitters.
2. Add directory selection and file list in the left column.
3. Connect the existing Yamaha parsers and populate the middle voice list.
4. Move format diagnostics into the middle-column memo.
5. Add the read-only hex grid and source offsets.
6. Add verified VMEM parameter descriptors and the parameter tree.
7. Implement parameter-to-byte and byte-to-parameter selection.
8. Add other format adapters only after their record boundaries and mappings
   are tested.

The first GUI milestone must be usable for raw VMEM and Yamaha 4OP SysEx files.
It does not imply universal MidiQuest/TXconvert or FB-01 editor support.

## 6. Safety and data integrity

- Selecting files and voices is read-only.
- No conversion, repair or normalization occurs as a side effect of selection.
- All source offsets and lengths are bounds-checked.
- Large files are not copied into unbounded UI strings; the hex view uses
  scrollable byte data and a visible range.
- Conversion, repair and export remain explicit user actions.
- Unknown bytes and unparsed chunks are preserved when exporting raw data.


## 4. Lazarus Form Designer ownership

All visual controls and their properties are defined in
`apps/MDX4OP_GUI/frmMain.lfm`. The Pascal unit declares the streamed controls
as published fields and contains event handlers, state management and parsing
logic only. Do not construct controls dynamically in `frmMain.pas`; doing so
makes the main window unavailable for normal visual editing in Lazarus Form
Designer. Changes to layout, control hierarchy, sizes, anchors, splitters,
captions, tab order and visual properties belong in the LFM resource.
