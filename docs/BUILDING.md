# Building the tools

## MidiQuest Extractor (Free Pascal)

The extractor is a command-line application and does not require the Lazarus LCL.

From the repository root, create the output directories and compile:

### Linux

```sh
mkdir -p bin lib
fpc -Fu./core -FE./bin -FU./lib apps/MidiQuest_Extractor/MidiQuest_Extractor.lpr
./bin/MidiQuest_Extractor --help
```

On Debian/Ubuntu, the compiler and FCL units used by the project can be installed with:

```sh
sudo apt-get install fp-compiler fp-units-fcl
```

### Windows (PowerShell)

Install Free Pascal with the FCL packages, open PowerShell in the repository root, and run:

```powershell
New-Item -ItemType Directory -Force bin,lib | Out-Null
fpc -Fu.\core -FE.\bin -FU.\lib apps\MidiQuest_Extractor\MidiQuest_Extractor.lpr
.\bin\MidiQuest_Extractor.exe --help
```

The project uses the FCL Zipper and ZStream units for ZIP and gzip/SQZ support. Make sure the FCL package containing those units is installed for the selected compiler.

## Universal MIDI SysEx Extractor (Free Pascal)

This is a separate, model-independent command-line utility. It supports Standard MIDI File formats 0, 1 and 2 and does not require Lazarus or the FCL Zipper package.

Linux:

```sh
mkdir -p bin lib
fpc -Fu./core -FE./bin -FU./lib apps/MIDI_SysEx_Extractor/MIDI_SysEx_Extractor.lpr
./bin/MIDI_SysEx_Extractor --help
```

Windows (PowerShell):

```powershell
New-Item -ItemType Directory -Force bin,lib | Out-Null
fpc -Fu.\core -FE.\bin -FU.\lib apps\MIDI_SysEx_Extractor\MIDI_SysEx_Extractor.lpr
.\bin\MIDI_SysEx_Extractor.exe --help
```

## Yamaha 4OP CLI and FB-01 converter

Build the standalone native Pascal FB-01 converter first. It is a separate GPL-3-or-later executable and is not linked into the LGPL-2 core:

### Linux

```sh
mkdir -p bin lib
fpc -Fu./core -Fu./tools/FB01_Converter_Pascal -FE./bin -FU./lib tools/FB01_Converter_Pascal/fb01_converter.lpr
./bin/fb01_converter --help
```

### Windows (PowerShell)

```powershell
New-Item -ItemType Directory -Force bin,lib | Out-Null
fpc -Fu.\core -Fu.\tools\FB01_Converter_Pascal -FE.\bin -FU.\lib tools\FB01_Converter_Pascal\fb01_converter.lpr
.\bin\fb01_converter.exe --help
```

Then compile the shared-core MDX4OP command-line application into the same `bin` directory:

```sh
fpc -Fu./core -FE./bin -FU./lib apps/MDX4OP_CLI/MDX4OP_CLI.lpr
./bin/MDX4OP_CLI --help
```

Keeping both executables in `bin/` enables `MDX4OP_CLI --import-fb01` and its legacy alias `--import-txconvert` to invoke the native converter for TFI/VGI sources. The FB-01 executable itself does not require Python.

## Lazarus projects

Open the corresponding project file in Lazarus:

- `projects/MidiQuest_Extractor/MidiQuest_Extractor.lpi`
- `projects/MDX4OP_CLI/MDX4OP_CLI.lpi`
- `projects/MDX4OP_GUI/MDX4OP_GUI.lpi`

The GUI project requires a Lazarus installation with the LCL widgetset configured. The extractor and CLI projects are console applications and do not require the LCL.

## Regression tests

The GitHub Actions workflow installs Free Pascal on Ubuntu, builds the MidiQuest extractor, universal MIDI SysEx extractor, Yamaha CLI and standalone FB-01 converter, runs the console regression programs, and exercises the supplied MidiQuest 6 and MidiQuest 12.2 samples. To run the tests locally, compile and execute each `tests/*.lpr` program with the same `-Fu./core -FE./bin -FU./lib` paths (plus `-Fu./tools/FB01_Converter_Pascal` for converter tests).

The automated workflow currently verifies Linux x86-64 and publishes tested executables as workflow artifacts. Windows and macOS builds should be treated as unverified until run on those platforms; the Windows commands above are build instructions, not a claim of a tested release binary.


### CI artifacts

Successful GitHub Actions runs publish these Linux x86-64 artifacts:

- `mdx-tool-linux-x86_64` — MidiQuest Extractor, universal MIDI SysEx Extractor, MDX4OP CLI, native FB-01 converter and checksums.
- `fb01-converter-linux-x86_64` — the standalone FB-01 converter executable.
- `mdx4op-gui-linux-x86_64` — the Lazarus GUI executable (GTK2 build).

These are Linux binaries. Windows and macOS are not yet covered by the automated build.
