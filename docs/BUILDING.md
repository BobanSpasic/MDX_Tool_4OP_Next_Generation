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

## Yamaha 4OP CLI

Compile the shared-core command-line application:

```sh
fpc -Fu./core -FE./bin -FU./lib apps/MDX4OP_CLI/MDX4OP_CLI.lpr
```

## Lazarus projects

Open the corresponding project file in Lazarus:

- `projects/MidiQuest_Extractor/MidiQuest_Extractor.lpi`
- `projects/MDX4OP_CLI/MDX4OP_CLI.lpi`
- `projects/MDX4OP_GUI/MDX4OP_GUI.lpi`

The GUI project requires a Lazarus installation with the LCL widgetset configured. The extractor and CLI projects are console applications and do not require the LCL.

## Regression tests

The GitHub Actions workflow installs Free Pascal on Ubuntu, builds the extractor and Yamaha CLI, runs the console regression programs, and exercises the supplied MidiQuest 6 and MidiQuest 12.2 samples. To run the tests locally, compile and execute each `tests/*.lpr` program with the same `-Fu./core -FE./bin -FU./lib` paths.

The automated workflow currently verifies Linux x86-64 and publishes the tested `MidiQuest_Extractor` and `MDX4OP_CLI` executables as the `mdx-tool-linux-x86_64` artifact. After extracting that artifact on Linux, verify the files with `sha256sum -c SHA256SUMS`. Windows and macOS builds should be treated as unverified until run on those platforms; the Windows commands above are build instructions, not a claim of a tested release binary.
