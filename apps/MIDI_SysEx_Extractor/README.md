# Universal MIDI SysEx Extractor

This is a standalone Free Pascal command-line program. It is independent of Yamaha and does not decode or filter by manufacturer ID.

## Build

From the repository root:

```sh
mkdir -p bin lib
fpc -Fu./core -FE./bin -FU./lib apps/MIDI_SysEx_Extractor/MIDI_SysEx_Extractor.lpr
```

## Run

```text
MIDI_SysEx_Extractor <input.mid|input.midi> <empty-output-directory>
MIDI_SysEx_Extractor --help
```

The input extension is not used to determine the format. The shared SMF scanner locates and validates an `MThd` header and supports SMF formats 0, 1 and 2, including files where the SMF data is embedded in a wrapper such as RIFF/RMID.

## Output

- `sysex_XXXXXX_track_XXXX.syx`: complete SysEx messages beginning with F0, including messages continued through one or more F7 events.
- `sysex_XXXXXX_track_XXXX.partial.syx`: unterminated F0 messages. No F7 terminator is invented.
- `events/event_XXXXXX_track_XXXX_f0.bin`: original F0 event status byte followed by its exact event payload.
- `events/event_XXXXXX_track_XXXX_f7.bin`: original F7 event status byte followed by its exact event payload. This includes continuations and standalone escape events.
- `manifest.txt`: SMF format, track count, division, source offsets, event status, payload lengths, termination/7-bit observations, raw event paths and extraction totals.

Messages are assembled independently within each track. F7 events with no pending F0 message are preserved as standalone escape events rather than being misrepresented as complete SysEx messages. The tool does not remove manufacturer bytes, recalculate checksums, normalize payloads, or modify the source MIDI file.

The output directory must be empty to avoid overwriting prior extraction results. The extractor is an event/payload recovery utility, not a complete MIDI player or a semantic decoder of arbitrary F7 escape data.
