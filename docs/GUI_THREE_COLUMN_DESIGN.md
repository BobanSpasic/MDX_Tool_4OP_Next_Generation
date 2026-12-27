# Lazarus GUI: three-column inspection workspace

## Purpose

The GUI is a file-oriented librarian and binary-inspection workspace. The selected file is the source of truth: the left pane selects it, the middle pane lists records/voices/performances found inside it, and the right pane explains the bytes for the selected item.

The existing command-line tools remain available. The GUI must call shared parser/import/validation units rather than implement a second copy of each file format.

## Main window layout

Use a top command strip and three resizable columns below it. The three columns occupy the full remaining client area.

```text
+------------------------------------------------------------------------------------------+
| Target model | Analyze | Import | Export | Split | Join | Repair | Normalize | ...        |
+----------------------+----------------------------+--------------------------------------+
| LEFT: source browser | MIDDLE: contents           | RIGHT: selected item                  |
| Drive selector       | Voices / performances list | Structured hexadecimal view          |
| Folder tree/list     |                            | [offset] [00..0F]                      |
|                      |                            |                                      |
| -------------------  |                            |                                      |
| Files in folder      |                            |                                      |
|                      |                            |                                      |
|                      |----------------------------|--------------------------------------|
|                      | File findings / validation | Parameter tree                        |
|                      | format, counts, warnings   | click parameter -> highlight bytes    |
+----------------------+----------------------------+--------------------------------------+
```

- Use nested `TPanel` controls and `TSplitter` controls. The left and middle columns have adjustable widths; the right column takes the remaining width.
- The left and middle columns each have an independently draggable horizontal splitter.
- Persist sensible default widths and splitter positions in GUI settings later.
- Minimum widths should keep the file names, voice names, and hexadecimal columns usable.

## Left column: source browser

Upper section:
- Drive selector (`TDriveComboBox` or platform-appropriate equivalent).
- Folder navigation (`TDirectoryListBox`, tree view, or equivalent).
- Changing the drive/folder refreshes the file list and clears stale analysis/selection state.

Lower section:
- File list (`TFileListBox` or `TListView`) for the selected folder.
- Show filename, extension and optionally file size/date in details mode.
- Single click selects and analyzes a file. Double click may open a dedicated editor later; it must not be required for inspection.
- Provide an all-files filter by default, with optional format filters.
- Never modify a source file merely by selecting it.

## Middle column: file contents and findings

Upper section:
- List all detected voices, performances, banks, parts, or other independently selectable records.
- Display a stable ordinal, record type, name when known, and any useful slot/bank number.
- For a bank, list each voice separately. For a performance/library container, list its performances/entries separately.
- Selecting a row updates the right-hand inspector.
- If a format has no understood internal record structure, show one clearly labelled raw-file entry rather than inventing voice boundaries.

Lower section:
- Read-only findings/log panel.
- Report detected format and confidence/evidence, file size, number and type of contained records, offsets and lengths, model identification when known, checksum/7-bit validation, truncation, malformed structures, unsupported chunks and unknown data.
- Distinguish **invalid/damaged**, **valid**, **partially understood**, and **unknown**. A format that is merely unsupported must not be called damaged.
- Preserve parser diagnostics and make the log selectable/copyable.
- Keep the file-level findings visible when the user changes the selected voice; append or separate item-specific findings rather than erasing the analysis.

## Right column: structured hexadecimal inspector

Upper section:
- Show the selected record as a 16-byte-per-row hexadecimal grid with relative offsets.
- Include a printable ASCII column where appropriate, without treating arbitrary binary bytes as text.
- The view is read-only initially. Editing can be a later explicit mode with validation and undo.
- Keep the original file offset visible in addition to the record-relative offset.
- For a SysEx record, identify framing bytes, manufacturer/model/command header, payload, checksum and terminator separately.
- For raw voice records, identify the known parameter regions and retain all unclassified bytes.

Color scheme (consistent across formats):
- Header and footer/framing: one neutral distinct color.
- Each known parameter group: its own stable color.
- Checksum and length fields: separate accent where useful.
- Unknown/reserved bytes: neutral grey.
- Active parameter selection: strong highlight drawn over the group color.
- Add a small legend; do not rely on color alone. Each group also has a textual label.

## Parameter tree and byte mapping

Lower section of the right column:
- Hierarchical `TTreeView` grouped by format and parameter family.
- For Yamaha 4OP VMEM, start with four operator groups (OP4, OP2, OP3, OP1), global voice parameters, and model-specific/extension bytes.
- Expand known packed fields into named bit fields only when the mapping is verified. For example, a packed byte such as AME/EBS/KVS should show its bit ranges and decoded values, not pretend that it is one scalar parameter.
- Selecting a parameter highlights its exact byte or byte range in the hex view and scrolls it into view.
- Selecting a byte/group in the hex view should select the corresponding parameter tree node when a mapping exists.
- A parameter entry should carry a format-aware byte offset, length, bit offset and bit length. Do not use display text as the source of the mapping.
- For SysEx, parameter offsets must include the frame/payload displacement so the highlighted range maps to the actual source file.
- If the same logical parameter is stored differently by another model or file format, use a format-specific mapping adapter.

## Data model / architecture

Keep UI code thin. Introduce shared inspection records, e.g.:

- File inspection: detected format, confidence, file size, diagnostics, and record collection.
- Record: kind (voice/performance/bank/part/raw), name, model, source offset, byte length, framing segments, checksum status and parser status.
- Parameter descriptor: stable ID, display name, group ID, source-relative offset, byte length, bit offset/length, raw value and optional decoded value.
- Byte segment: source-relative offset, length, semantic role (header, payload group, checksum, footer, unknown) and color/group key.

Format adapters should produce these records for SysEx, raw VMM/VMEM, TXconvert-native imports, MidiQuest containers, V50 files and later formats. The GUI should not infer proprietary boundaries from file extensions alone.

## Error handling and safety

- File selection and inspection are read-only.
- Check all offsets and lengths against the file size before reading or displaying bytes.
- Limit the amount of data loaded into the hex grid for very large files; support paging/windowing.
- Do not allocate one GUI row per byte for arbitrarily large containers.
- Preserve original source bytes and unknown sections.
- Clearly report partial parsing and unsupported formats.
- Conversion, repair, normalization and export remain explicit commands with separate output paths and confirmation where overwriting is possible.

## Implementation order

1. Replace the current single-log form with the resizable three-column shell and source browser.
2. Connect file selection to existing SysEx/Yamaha 4OP scanners and show file-level findings.
3. Populate voice rows for validated VCED and VMEM structures; add raw-file fallback.
4. Add the structured hex grid and verified VMEM parameter groups.
5. Add exact parameter-to-byte highlighting and reverse byte-to-tree selection.
6. Add format adapters incrementally for TXconvert import formats, MidiQuest containers, V50 disk/performance data and other supported formats.
7. Add performance/part editors only after their record layouts and parameter maps are validated.

## Current scope boundary

The initial GUI milestone should not claim universal support for every TXconvert or MidiQuest format. It should display known formats accurately, preserve unknown bytes, and label unsupported or ambiguous records honestly. The parameter tree must only name fields whose byte/bit mapping is grounded in the corresponding format adapter.
