# Testing with real Yamaha files

This guide is the recommended first test pass before connecting any synthesizer. It uses files copied from your own SysEx/MIDI archives and does not require MIDI hardware.

## 1. Preserve the originals

Make a working copy of your test collection. Keep the original files read-only and write all generated output to a separate directory. The inspection commands below do not modify their input files.

Suggested test corpus:

- One known-good TX81Z single-voice SysEx file.
- One TX81Z 32-voice VMEM bank.
- One DX11/V2 voice or bank containing its ACED2/PEG data, if available.
- One V50 voice/bank with its ACED3/ACED2/ACED data, if available.
- One YS-series or DS55 file if you have examples with EFEDS or DELAY.
- One Standard MIDI File containing SysEx events.
- At least one deliberately damaged copy (never the only copy) for negative tests.

Do not assume a file's model from its extension or filename. Keep a note of the synthesizer/application that produced it where known.

## 2. Build

Build the command-line application from the repository root:

```sh
mkdir -p bin lib
fpc -Fu./core -FE./bin -FU./lib apps/MDX4OP_CLI/MDX4OP_CLI.lpr
```

The Lazarus GUI project is under `apps/MDX4OP_GUI`; the CI workflow builds it independently.

## 3. Read-only inspection

Run the general scan first:

```sh
./bin/MDX4OP_CLI --info path/to/voice-or-bank.syx
./bin/MDX4OP_CLI --yamaha4op path/to/voice-or-bank.syx
```

For a bank, inspect the 32 voice names:

```sh
./bin/MDX4OP_CLI --voices path/to/bank.syx
```

For MIDI files, use the independent universal extractor:

```sh
./bin/MIDI_SysEx_Extractor --help
```

It handles SMF formats 0, 1 and 2 and RMID-wrapped SMF. Its output should go to a new empty directory.

## 4. Safe transformation checks

Only after inspection, test transformations on copies:

```sh
./bin/MDX4OP_CLI --split path/to/bank.syx work/split-tx81z tx81z
./bin/MDX4OP_CLI --join work/split-tx81z work/rejoined.syx tx81z
./bin/MDX4OP_CLI --compare work/split-tx81z/01_VOICE_NAME.syx path/to/reference-voice.syx
```

Replace the example filename with the actual filename produced by `--split`. Use the correct model argument only when the source model is known. The accepted aliases include `dx11` and `v2` for the same model profile.

The join operation fills unspecified bank slots with initialized voices. Do not use its output as a replacement for the source bank until you have compared and listened to it.

Checksum repair and normalization write new files. Keep the input path and output path different:

```sh
./bin/MDX4OP_CLI --repair-checksums damaged-copy.syx repaired-copy.syx
./bin/MDX4OP_CLI --normalize-v50 v50-copy.syx v50-normalized.syx
```

V50 normalization is deliberately V50-only. Do not run it on TX81Z, DX11/V2, YS, DS55 or unidentified files.

## 5. What to report

For each test file, record:

- Original filename, byte size and source/model if known.
- CLI output from `--info` and `--yamaha4op`.
- Whether model identification agrees with the known source.
- For banks, all 32 names and whether split/join preserves the expected voices.
- Any warnings, rejected frames, unknown extension identifiers or checksum errors.
- Whether generated SysEx imports correctly into the relevant editor/synth.

For a useful regression report, include the original file (or a small representative sample), the exact command, and the complete terminal output. Remove personal or proprietary material before sharing.

## Important limits

Passing the automated suite confirms software behavior against the checked-in fixtures; it does not certify every third-party file or prove hardware compatibility. Unknown extension data is currently reported by the generic parser, but arbitrary unknown extensions are not yet guaranteed to survive a voice load/save cycle. Keep untouched originals until preservation behavior has been verified for each format you use.
