# Legacy CLI migration and corrections

The old `MDX_Tool_4OP` command line is the behavioral reference for the new CLI. Its existing options should be retained where their semantics are safe, with clearer long-option names and non-zero exit codes on failure.

## Confirmed defects in the predecessor

* The option table declares `--dir`, but some operations request `GetOptionValue('d', 'outdir')`. The long name must consistently be `dir`.
* `PosBytes` rejects a search pattern whose length equals the stream size. The valid boundary is pattern length greater than stream size, not greater-than-or-equal.
* `SameArrays` compares using only the first array's length. It must reject unequal lengths before comparing bytes.
* Recursive file discovery attempts to recurse into ordinary files because it does not check the directory attribute.
* Search routines should call `FindClose` only after a successful `FindFirst`, and should filter directories from file results.
* Filename sanitization must handle an empty result before indexing its last character.
* Repair must not silently zero-fill missing data. The new repair API will distinguish safe reconstruction from speculative recovery and report every changed byte/range.

The new shared `untSafeFileUtils` unit implements corrected byte comparison, exact-boundary byte search, filename sanitization and directory-attribute-aware recursive file enumeration.

## Compatibility policy

The new CLI preserves recognizable operations as they are migrated. The first safe repair operation is checksum-only: it changes checksum bytes only when frame structure and 7-bit payload are valid, then verifies the result. Broader heuristic recovery remains unimplemented. Any operation that writes data requires an explicit output path and must leave the source untouched.


## Ported into the successor CLI

The new CLI now includes:
* `--info` and `--yamaha4op` for generic frame and Yamaha 4OP structure reporting.
* `--validate-v50` for explicitly selected V50 VCED range checks.
* `--voices` for listing the names in a validated 32-voice VMEM bank.
* `--split` for splitting a validated bank into 32 single-voice SysEx files, with an explicit model profile.
* `--join` for combining single-voice SysEx files into a VMEM bank.
* `--hash` for SHA-256 voice fingerprints at the original parameter levels.
* `--compare` for hash-level comparison plus packed VMEM byte-difference counts.
* `--dupes` for recursive duplicate-fingerprint grouping.
* `--normalize-v50` for opt-in V50-only parameter clamping, with unknown and unrelated extensions rejected and DELAY/EFEDS left untouched.
* `--repair-checksums` for conservative checksum-byte correction. It refuses malformed or unsupported frames, preserves all other bytes and writes a separate output file.

The split serializer now follows the selected model profile. TX81Z emits ACED, DX11 emits ACED2 followed by inherited ACED, V50 emits ACED3/ACED2/ACED, and DX21 emits the base VCED only. DELAY and EFEDS are not emitted as TX81Z/DX11/V50 voice extensions.

## Remaining migration

The original repair heuristics, non-V50 normalization profiles, filename renaming, crop/transcribe operations and legacy MidiQuest-specific recovery still need dedicated implementations and regression fixtures. They should not be ported as blind byte-copy routines. Each operation must report which frames and parameter blocks it acted on, preserve the original input, and write to a separate output path.


The CLI model parser accepts `v2`, `dx11`, and `dx11/v2` as aliases for the same internal `ymDX11` model. The optional `Yamaha ` prefix is also accepted. No separate V2 profile or enum exists.
