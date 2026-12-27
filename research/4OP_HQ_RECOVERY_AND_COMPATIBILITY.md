# 4OP HQ recovery notes and Yamaha 4-operator compatibility evidence

**Status:** partial secondary-source recovery. The original 4OP HQ website at
`nuxmicromedia.com/4ophq/` was not retrievable during this research pass.
No complete mirror, downloadable site snapshot, or verified copy of its original
comparison tables has been recovered. The links below are leads and surviving
references, not proof that every archive object is still downloadable.

## 1. Recovery leads for the original 4OP HQ

- Original homepage, all Wayback captures:
  https://web.archive.org/web/*/http://nuxmicromedia.com/4ophq/
- All archived paths below the original site:
  https://web.archive.org/web/*/http://nuxmicromedia.com/4ophq/*
- Referenced DX100 patch page:
  https://web.archive.org/web/*/http://nuxmicromedia.com/4ophq/cgi-bin/dx4op.cgi?mode=dx100
- A surviving forum discussion identifies a DX100 SysEx bank as originating
  from 4OP HQ and names `dx100_2.syx`; it also mentions
  `DX27-100_Presets.zip`. The forum post is a provenance lead, not a verified
  download:
  https://forum.image-line.com/viewtopic.php?t=200120

The Wayback links should be checked manually. Archive wildcard pages can exist
without the underlying binary assets or CGI output being captured.

## 2. Surviving 4OP Librarian material

Takashi Suzuki's 4OP Librarian page describes a Macintosh librarian for Yamaha
4-operator synthesizers and advertises a collection of more than 3,000 patch
files. The page lists support for:

- DX100, DX21, DX27, DX27S
- TX81Z, DX11
- WT11, TQ5
- YS100, YS200, B200
- V50 (support noted by the author as not tested on every instrument)

Surviving links listed by that page:

- Patch collection: https://www.tcp-ip.or.jp/~setsu/4OPPatchFiles.sit.hqx
- 4OP Librarian 1.0.8:
  https://www.tcp-ip.or.jp/~setsu/4oplibrarian1.0.8.sit.hqx

These are legacy StuffIt/HQX downloads. Their continued availability and
contents have not yet been verified. A contemporaneous Info-Mac archive
announcement independently repeats the librarian's supported-model list and
describes its ability to receive bulk dumps and store up to 32 voices per file:
https://groups.google.com/g/fj.sys.mac/c/t-evVMV4ViQ

**Project use:** if the patch collection can be downloaded and unpacked, treat
it as a real-world regression corpus. Preserve original filenames and hashes;
identify each file's actual format before assigning a model label. Do not assume
that a librarian's model support list proves every file is model-exclusive.

### Additional surviving librarian and editor archives

Further searches found independent records for 4OP Librarian and a current
4-operator editor project:

- Info-Mac's archived 1998 digest reproduces the 4OP Librarian 1.0.4
  announcement and its supported-model list (DX100, DX21, DX27, DX27S,
  TX81Z, WT11, TQ5, YS100, YS200, B200, DX11 and V50):
  https://info-mac.org/viewtopic.php?t=10722
- Info-Mac's 2000 digest reproduces the 1.0.6 announcement and identifies an
  archived binary path, `/info-mac/gst/4op-librarian.hqx`, with a 594 KB
  download size:
  https://groups.google.com/g/fj.sys.mac/c/t-evVMV4ViQ
- Macintosh Repository has a separate 4OP Librarian catalogue entry:
  https://www.macintoshrepository.org/applications/?c=19&p=17
- Vector Japan's 4OP Librarian record describes support for DX100, DX21,
  DX27/DX27S, TX81Z, WT11, TQ5, YS100/YS200, B200, V2 and V50, and confirms
  the editor handles one-voice and 32-voice SysEx:
  https://www.vector.co.jp/soft/mac/art/se042802.html
- Martin Tarenskeen's Ctrlr panel page (updated 2026) lists support for
  DX100, DX27/DX27S, DX21, TX81Z, DX11 (= V2), WT11, YS100/YS200, TQ5,
  B200, DS55 and V50:
  https://ctrlr.martintarenskeen.nl/

These are independent confirmations of the broad instrument family and
librarian workflows, not a recovered copy of 4OP HQ's original comparison
tables. The Info-Mac announcement is particularly useful because it records
the original application's intended SysEx workflow and 32-voice file model.
The Vector and Ctrlr pages list V2 and DX11 in separate catalogues. The user
has confirmed that Yamaha V2 and Yamaha DX11 are regional names for the same
instrument, not separate models. Treat V2 as an alias of DX11 throughout model
profiles, identification, conversion and UI; do not create a separate V2 model
enum or compatibility profile. The Ctrlr page also adds DS55 to the list of
instruments handled by later editors. Editor support alone does not prove
identical parameter maps or byte-compatible SysEx.

## 3. Confirmed compatibility facts from Yamaha documentation

### DX21 / DX27 / DX100 versus TX81Z

The TX81Z owner's manual explicitly states that the TX81Z uses the same basic
four-operator, eight-algorithm FM architecture as the DX21, DX27 and DX100, and
that voice data can be exchanged. It also documents important differences:

- DX21/DX27/DX100 operators generate sine waves only; TX81Z adds selectable
  operator waveforms.
- DX21/DX27/DX100 do not provide fixed-frequency operator mode.
- TX81Z provides additional fine frequency adjustment.
- The envelope release-rate ranges differ; a DX21/27/100 release value of
  zero is raised to one when received by the TX81Z.
- EG shift is not present on DX21/27/100 and is ignored when TX81Z data is
  loaded there.
- Pitch EG and chorus parameters absent on the DX21/27/100 are set to off or
  zero during compatible transfers.
- The TX81Z pitch-bias curve/range differs from the DX27/100 implementation.

Sources:
- TX81Z owner's manual, compatibility section:
  https://www.polynominal.com/site/studio/gear/sold/yamaha_tx81Z/yamaha-tx81z-manual.pdf#page=48
- Manual mirror with the same compatibility passage:
  https://www.manualowl.com/m/Yamaha/TX81Z/Manual/450266?page=48

**Implementation consequence:** a shared VCED-compatible core does not mean
the models are sonically or semantically identical. Conversion should emit a
loss report for non-sine waveforms, fixed-frequency mode, fine frequency,
envelope differences, pitch EG and model-specific pitch-bias behavior. Never
silently describe this conversion as lossless.

### TX81Z SysEx structures

The TX81Z manual's System Exclusive chapter documents the following families:

- VCED: common voice-edit parameters compatible with DX21/27/100.
- ACED: additional TX81Z voice parameters.
- PCED: performance edit data.
- VMEM: 32 voices, containing VCED and ACED parameters for each voice.
- PMEM: 32 performance records (24 internal memories plus 8 initial
  performances).
- SYS data and program-change table.
- Effect data for delay, pan and chord.
- User octave and full-keyboard microtuning data.

The manual gives VMEM payload geometry as 128 × 32 = 4,096 bytes, and PMEM
geometry as 10 + (76 × 32) = 2,442 bytes of data in its universal SysEx frame.

Sources:
- TX81Z manual, SysEx data format:
  https://www.thesnowfields.com/manuals/Yamaha%20TX81Z.pdf#page=69
- TX81Z manual, SysEx data format and message groups:
  https://bohnes.de/media/YamahaTX81Z%20english.pdf#page=67

**Implementation consequence:** voice, performance, system, effect and
microtuning data are distinct structures. Parsers should identify and preserve
each structure independently. A voice-only converter must not discard
performance or microtuning messages merely because it cannot yet edit them.

## 4. Model-identification implications

The material recovered here supports the following conservative rules:

1. A generic VCED voice is not enough to distinguish DX21/DX27/DX100 from a
   TX81Z-family instrument; the common voice format is intentionally compatible.
2. ACED is evidence of Yamaha 4-OP extended voice data, but it is not a unique
   TX81Z signature: later models can carry earlier extension blocks as part of
   their compatibility data. Treat ACED alone as ambiguous model evidence.
3. Presence of active PEG data is evidence against a plain DX21/DX27/DX100
   voice profile and is consistent with DX11/V50-generation capabilities.
   The TX81Z manual says TX81Z itself does not provide PEG. PEG data therefore
   helps separate the older DX21/DX27/DX100 family from later models, but does
   not distinguish DX11 from V50.
4. The 32-voice VMEM geometry is documented for TX81Z but should not by itself
   be treated as a unique TX81Z signature; banks can be assembled or converted.
5. Performance, effect, system and microtuning identifiers are stronger
   structural clues than voice count, provided the exact identifier is
   documented for the source model. A 100-record collection may resemble a
   V50-sized memory, but librarians and user-assembled banks can contain any
   number of voices; count must never identify V50 on its own.
6. DS-55 DELAY and YS EFEDS data should remain separate from TX81Z/DX11/V50
   model claims. Preserve unknown or out-of-profile extension frames.

The detector therefore treats ACED-only files and 100-record collections as
ambiguous; model identification requires stronger, model-specific evidence.

These notes do not validate every current detector score or identifier mapping.
The model-identification implementation must continue to be checked against
official model-specific service manuals and known-good SysEx fixtures. In
particular, do not promote voice-count heuristics to hard identification rules.

## 5. Immediate follow-up work

- Retry the Wayback captures and legacy patch archive from a browser or a
  machine that can access those hosts; record capture timestamps and hashes.
- If the StuffIt archive is recoverable, unpack it in an isolated directory,
  inventory all files, and classify formats before importing fixtures.
- Add only verified source-model/format facts to the model capability matrix.
- Turn each documented conversion difference above into a field-level
  conversion warning and regression test.
- Keep provenance metadata on every recovered patch; do not relabel a patch
  based only on its filename or the librarian's supported-model list.

## References consulted

- Yamaha TX81Z owner's manual, compatibility section and SysEx chapter (links
  above).
- 4OP Librarian author's surviving product/download page:
  https://www.tcp-ip.or.jp/~setsu/
- Info-Mac 4OP Librarian announcement:
  https://groups.google.com/g/fj.sys.mac/c/t-evVMV4ViQ
- 4OP HQ reference in the Image-Line forum:
  https://forum.image-line.com/viewtopic.php?t=200120
- DXconvert/TXconvert project documentation and archives already recorded in
  [DXconvert findings](DXCONVERT_FINDINGS.md). The current upstream overview
  states that DX/TXconvert handles more than 70 formats across 6-, 4- and
  2-operator Yamaha FM instruments:
  https://dxconvert.martintarenskeen.nl/
