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
