# Native Free Pascal FB-01 converter — implementation notes

The Python wrapper is a temporary reference implementation and is not the target architecture. The replacement is being developed as a standalone Free Pascal application under `tools/FB01_Converter_Pascal`, separate from the LGPL-2 MDX4OP core.

## Licensing boundary

The checked-in DXconvert/TXconvert reference archives identify their engine as GPL-3. The existing MDX4OP core is LGPL-2-only. The Pascal port must therefore remain a separate GPL-3-or-later executable/package unless a compatible additional licence is obtained. Do not link GPL conversion units into MDX4OP core. Shared interchange should use documented files or a process boundary.

## Native data model

- One FB-01 voice is 64 raw bytes.
- A full FB-01 bank contains 48 voices (3,072 bytes).
- The first seven bytes are the voice name field.
- Raw voice data is retained byte-for-byte; decoding must not normalize reserved or undocumented fields.

## Porting order

1. Raw voice/bank container and strict length validation.
2. FB-01 single-voice and bank SysEx framing, nibble packing, checksums and all supported message headers.
3. Field-level FB-01 <-> Yamaha 4OP conversion, with explicit conversion profile and loss report.
4. TFI/VGI and other input adapters.
5. CLI regression fixtures, then GUI integration.

The raw data layer is the first completed foundation only. It is not yet a SysEx converter and does not claim conversion support. The FB-01 SysEx headers/checksum rules and conversion maps will be implemented against the checked-in reference research and regression fixtures, with unknown/reserved bytes preserved.
