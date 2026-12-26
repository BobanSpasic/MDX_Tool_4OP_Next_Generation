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

The new CLI will preserve recognizable operations such as information, voice listing, split/join and repair as they are migrated. It must not report success for an operation that has not yet been ported. Destructive operations will require an explicit output path or backup policy.
