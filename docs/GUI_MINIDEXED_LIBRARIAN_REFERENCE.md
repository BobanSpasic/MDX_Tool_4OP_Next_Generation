# Lazarus GUI reference: MiniDexedLibrarian

The main workspace in MDX Tool follows the three-column organization used by the
**Librarian** tab in
[BobanSpasic/MiniDexedLibrarian](https://github.com/BobanSpasic/MiniDexedLibrarian),
rather than introducing a different navigation metaphor.

## Reference elements retained

| MiniDexedLibrarian | MDX Tool |
|---|---|
| `pnFileManager` / `lbFiles` | Left column: folder selector and file list |
| `pnVoiceManager` / `lbVoices` | Middle column: voices, performances, banks, or records |
| `mmLog` at the bottom of the voice manager | Middle-bottom diagnostics and file analysis |
| `Splitter1` between file and voice managers | Resizable left/middle boundary |
| `Splitter2` between explorer and bank/performance area | Resizable middle/right boundary |
| Bank/performance area | Replaced by MDX Tool's source-aware hex inspector and parameter tree |

The reference form uses a compact file-manager pane (about 280 logical pixels),
a wider voice-manager pane (about 384 logical pixels), and a remaining right
workspace. MDX Tool's current form uses the same initial proportions and
resizable column boundaries.

## MDX Tool-specific behavior

- Selecting a file populates the middle list and diagnostic log.
- Selecting an item populates the right-hand hex view.
- The hex view distinguishes framing/header/footer bytes from verified Yamaha
  parameter groups.
- The parameter tree is linked to exact source byte ranges; selecting a
  parameter highlights and scrolls to those bytes.
- The inspector remains read-only during browsing. Conversion, repair, and
  export remain explicit commands.

## Implementation guidance

Keep the left and middle columns familiar to users of MiniDexedLibrarian:
folder/file navigation on the left, voice/record selection in the middle, and
diagnostics below that list. Do not copy MiniDexed-specific bank-slot controls
or instrument editing behavior into MDX Tool. The right column has a different
responsibility and should remain the byte/parameter inspector.

The Lazarus implementation is in `apps/MDX4OP_GUI/frmMain.pas`; its controls
are created in code. The form resource remains minimal. Preserve this layout
when adding new format adapters and converter commands.
