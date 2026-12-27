# Research

This directory contains research notes, format investigations, reference inventories, and compatibility studies that support the MDX Tool project.

Research documents should distinguish verified observations from hypotheses, record source references, and identify the fixtures and tests needed to validate any proposed format interpretation.

Planned topics include MidiQuest container formats, instrument-specific file formats, and third-party tools such as DXconvert. Keep implementation code in the appropriate source directories; this directory is for research and documentation.

## Yamaha 4-operator model research

- [4OP HQ recovery and compatibility evidence](4OP_HQ_RECOVERY_AND_COMPATIBILITY.md) — surviving 4OP HQ/archive leads, 4OP Librarian references, documented DX21/27/100-to-TX81Z compatibility differences, TX81Z SysEx structures, and conservative identification implications.

## Yamaha 4-operator parameter validation

- [Parameter-range audit](YAMAHA_PARAMETER_RANGE_AUDIT.md) — current V50-only range validation, table-category pitfalls, and evidence required before adding TX81Z/DX11/DX21 limits.

## DXconvert / TXconvert

- [Research plan](DXCONVERT_RESEARCH_PLAN.md) — prioritized TXconvert import and FB-01 conversion work.
- [Findings](DXCONVERT_FINDINGS.md) — source-verified FB-01 formats, SysEx structure, conversion paths, and licensing constraints.
- [Source inventory script](inspect_dxconvert.py) — inventories both checked-in archives.
- [Targeted source extractor](extract_dxconvert_paths.py) — extracts relevant FB-01 and TXconvert functions and format documentation.
- [TXconvert importer review extractor](extract_txconvert_importers.py) — extracts the complete TXconvert launcher plus targeted importer/conversion functions from both releases, including the complete top-level TXconvert launcher.
- [Generated report workflow](../.github/workflows/dxconvert-research.yml) — publishes reports from the two archives.

The ZIP archives are research fixtures. Do not treat generated inventories as compatibility tests or copy upstream code without first resolving its GPL-3 licensing against this repository's current LGPL-2-only terms.
