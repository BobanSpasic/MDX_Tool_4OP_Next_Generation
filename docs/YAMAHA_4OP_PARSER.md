# Yamaha 4-OP parsing and model profiles

## Standard dump frames

The parser recognizes standard Yamaha SysEx frames with the common six-byte header:

`F0 43 0n format size-msb size-lsb payload checksum F7`

* `format=03`: 4-operator VCED single-voice data, 93 payload bytes.
* `format=04`: 4-operator VMEM bank data, 4096 payload bytes.
* `format=7E`: Yamaha universal/LM extension data. The first ten payload bytes identify the extension.
* `format=10` and `format=24`: recognized V50 block-announcement families; these are reported but not decoded as voice data.

The declared payload length must match the exact frame length. The payload must be 7-bit clean. The checksum is calculated as the two's-complement 7-bit sum:

`checksum = (128 - (sum(payload) mod 128)) mod 128`

This intentionally avoids accepting a zero checksum as a blanket exception. A checksum mismatch is reported separately from malformed framing.

## Known universal extension identifiers

The initial identifier map is transcribed from the original project's `untParConst.pas`:

| Identifier | Interpretation |
|---|---|
| `LM  8976AE` | TX81Z ACED / AGED |
| `LM  8023AE` | DX11 ACED2 |
| `LM  8073AE` | V50 ACED3 |
| `LM  8976PE` | DX11 PCED |
| `LM  8073PE` | V50 PCED2 |
| `LM  8976PM` | DX11 PMEM |
| `LM  8073PM` | V50 PMEM2 |
| `LM  8036EF` | YS EFEDS |
| `LM  8054DL` | DS55 DELAY |

Unknown identifiers are retained and reported as unknown. They are not rejected merely because their meaning is not yet known.

## Model profile policy

The first profile table captures the extension ownership known by the project:

* DX21: base VCED/VMEM.
* TX81Z: ACED.
* DX11: ACED2.
* V50: ACED, ACED2 and ACED3.

DELAY and EFEDS are deliberately not attached to TX81Z or DX11. Their appearance in a Yamaha extension stream does not make them part of those instruments' voice model.

## Parameter range validation status

The original `untParConst.pas` range tables are now included with their original license notice. The validator uses the original V50 VCED/ACED/ACED2/ACED3 min/max tables. It requires exact block lengths and reports each out-of-range parameter by name and index. The ported voice class's legacy CheckMinMax and Normalize methods are now gated to the V50 model and no longer validate or modify DELAY/EFEDS fields.

Do not use the V50 range validator as a TX81Z or DX11 validator. Their model-specific legal ranges and bit encodings still need dedicated tables and reference dumps. The generic frame parser can already validate their SysEx framing and checksums without making that model-specific assumption.


## Voice-edit transmission order

The voice serializer emits model-specific extension messages before the base VCED message:

* TX81Z: ACED, then VCED.
* DX11: ACED2, ACED, then VCED.
* V50: ACED3, ACED2, ACED, then VCED.
* DX21: VCED only.

This order follows the DX11 service manual's explicit bulk transmission sequence (ACED2, ACED, VCED) and the V50 manual's sequence (ACED3, ACED2, ACED, VCED). The DX11 manual also documents that ACED2 is the extension added over TX81Z parameters, and the V50 adds ACED3.

References:
* [Yamaha DX11 Service Manual — MIDI data format, voice edit buffer bulk dump](https://analogpolyphonic.com/public/files/yamaha-dx11-service-manual.pdf)
* [Yamaha V50 Digital Synthesizer Owner's Manual — Voice data bulk dump](https://manualzz.com/doc/22289400/yamaha-v50-digital-synthesizer-product-manual)

Performance edit data (PCED/PMEM), program-change tables and system/effect bulk groups are separate from single-voice VCED/ACED data and remain outside the current voice serializer.


### Do not conflate DELAY/EFEDS with DX11 effect data

The recognized extension identifiers LM  8054DL (DS55 DELAY) and LM  8036EF (YS EFEDS) are separate Yamaha-family data blocks. They are not TX81Z/DX11 voice sections. The DX11 service manual describes its own performance/effect data separately: PCED and effect groups EFG1–EFG4 (Delay/Pan/Chord). Those performance/effect structures are not the same thing as the DELAY/EFEDS extension identifiers and are not yet decoded by the voice serializer.

Reference: [Yamaha DX11 Service Manual — PCED and EFG1–EFG4 effect data](https://analogpolyphonic.com/public/files/yamaha-dx11-service-manual.pdf).
