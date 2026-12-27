# MDX Tool Lazarus GUI — quick guide

## Workspace

The main window has three resizable columns.

### Left — folder and files

1. Use **Browse...** to choose a folder, or edit the folder path.
2. The lower list shows files in that folder.
3. Select a file to inspect it. Selection is read-only; it does not modify the source.

### Middle — voices and diagnostics

The upper list contains the voices or records recognized in the selected file. Select an entry to populate the inspector on the right.

The lower diagnostic log reports the detected format, record counts, source offsets, Yamaha structure/checksum status, unsupported extensions, truncation and other findings. Unsupported data is not automatically classified as damaged.

For very large inputs, the GUI limits the number of listed voice records and per-structure log details to keep the interface responsive. Unknown files receive a small raw-byte preview rather than being interpreted using guessed layouts.

### Right — hex and parameter inspector

The upper pane shows 16 bytes per row, with source-file offsets and an ASCII column where applicable. SysEx headers, checksums and footers have distinct colors. Payload bytes are colored by their verified parameter group.

The lower tree currently has verified mappings for:
- 128-byte Yamaha 4-OP VMEM records, including VMEM, AMEM and AMEM3 regions.
- 93-byte Yamaha 4-OP VCED payloads within their original SysEx frames.

Select a parameter in the tree to highlight its source byte range. Selecting a mapped byte in the hex view selects the corresponding parameter. Packed bytes whose bit layouts are not verified remain raw-byte entries.

ACED/ACED2 extension frames are reported by the parser, but are not yet independent selections in the inspector. They must not be confused with AMEM data stored in VMEM records.

## Operations

The toolbar provides the current model/profile selection and the available file operations, including bank splitting/joining, checksum repair and V50-only normalization. Operations validate their inputs and report errors in the diagnostic log. Review the output path and warnings before using generated files with hardware.

## Current scope

- The GUI is a Linux-build-tested Lazarus application; Windows and macOS CI builds are not yet provided.
- The Linux executable is published as the `mdx4op-gui-linux-x86_64` artifact in the [Lazarus GUI workflow](https://github.com/BobanSpasic/MDX_Tool_4OP_Next_Generation/actions/workflows/lazarus-gui.yml).
- Unknown formats remain visible as raw previews; the GUI does not invent parameter labels for unsupported records.
