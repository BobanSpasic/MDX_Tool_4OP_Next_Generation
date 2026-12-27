#!/usr/bin/env python3
"""Standalone FB-01 conversion front-end for the bundled TXconvert engine.

The GPL-3 TXconvert program is executed as a separate process. This wrapper
does not import or link its Python modules into MDX4OP.
"""
from __future__ import annotations

import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[2]
ARCHIVES = {
    "stable": ROOT / "research" / "DXconvert-3.2.4.zip",
    "beta": ROOT / "research" / "DXconvert-3.2.5beta.zip",
}
CACHE = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "mdx-fb01-converter"


def safe_extract(archive: Path, destination: Path) -> Path:
    destination.mkdir(parents=True, exist_ok=True)
    root = destination.resolve()
    seen: set[str] = set()
    with zipfile.ZipFile(archive, "r") as zf:
        for info in zf.infolist():
            name = info.filename.replace("\\", "/")
            raw_parts = name.split("/")
            if info.is_dir() and raw_parts and raw_parts[-1] == "":
                raw_parts.pop()
            if name.startswith("/") or any(p in ("", ".", "..") for p in raw_parts):
                raise ValueError(f"Unsafe archive member path: {info.filename}")
            normalized = "/".join(raw_parts).casefold()
            if normalized in seen:
                raise ValueError(f"Duplicate archive member path: {info.filename}")
            seen.add(normalized)
            mode = (info.external_attr >> 16) & 0xFFFF
            if mode and (mode & 0o170000) == 0o120000:
                raise ValueError(f"Symbolic link in archive rejected: {info.filename}")
            target = (root / Path(*raw_parts)).resolve()
            if root not in target.parents and target != root:
                raise ValueError(f"Archive member escapes destination: {info.filename}")
            if info.is_dir():
                target.mkdir(parents=True, exist_ok=True)
            else:
                target.parent.mkdir(parents=True, exist_ok=True)
                with zf.open(info, "r") as src, target.open("wb") as dst:
                    shutil.copyfileobj(src, dst)
    candidates = list(destination.rglob("txconvert.py"))
    if not candidates:
        raise FileNotFoundError("The selected archive does not contain txconvert.py")
    # The top-level launcher is the shortest path; ignore similarly named GUI files.
    candidates = [p for p in candidates if p.name == "txconvert.py"]
    launcher = min(candidates, key=lambda p: len(p.parts))
    return launcher


def get_engine(version: str, override: str | None = None) -> Path:
    if override:
        launcher = Path(override).expanduser().resolve()
        if not launcher.is_file() or launcher.name != "txconvert.py":
            raise FileNotFoundError("--engine-path must point to txconvert.py")
        return launcher
    archive = ARCHIVES[version]
    if not archive.is_file():
        raise FileNotFoundError(f"DXconvert reference archive not found: {archive}")
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    destination = CACHE / f"{version}-{digest[:12]}"
    if destination.exists():
        candidates = list(destination.rglob("txconvert.py"))
        if candidates:
            return min(candidates, key=lambda p: len(p.parts))
        shutil.rmtree(destination)
    return safe_extract(archive, destination)


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        description="Convert Yamaha FB-01 voices/banks to or from Yamaha 4OP formats."
    )
    p.add_argument("direction", choices=("to-fb01", "from-fb01", "to-4op"),
                   help="to-fb01: source formats -> FB-01; from-fb01: FB-01 -> 4OP; to-4op: source formats -> 4OP")
    p.add_argument("input", help="Input patch, bank, SysEx, MIDI or supported librarian file")
    p.add_argument("output", help="Output file (.fb1 for raw FB-01, .syx for SysEx, etc.)")
    p.add_argument("--target-model", choices=("tx81z", "dx21", "dx11", "v50"),
                   default="tx81z", help="4OP target model for from-fb01/to-4op")
    p.add_argument("--engine", choices=("stable", "beta"), default="beta",
                   help="TXconvert engine version (default: beta 3.2.5)")
    p.add_argument("--engine-path", help="Use an existing txconvert.py instead of extracting the bundled archive")
    p.add_argument("--channel", type=int, choices=range(1, 17), default=1,
                   help="MIDI channel written into SysEx output (1-16)")
    p.add_argument("--check", action="store_true",
                   help="Validate incoming Yamaha SysEx checksums")
    p.add_argument("--split", action="store_true",
                   help="Write individual patch files instead of one combined output")
    p.add_argument("--offset", default="0",
                   help="Ignore first/last offset bytes as supported by TXconvert")
    p.add_argument("--engine-help", action="store_true",
                   help="Show the upstream TXconvert command-line help")
    return p


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    source = Path(args.input).expanduser().resolve()
    output = Path(args.output).expanduser().resolve()
    if not source.is_file():
        parser.error(f"input file not found: {source}")
    if source == output:
        parser.error("input and output paths must be different")
    if not output.parent.exists():
        output.parent.mkdir(parents=True, exist_ok=True)

    try:
        launcher = get_engine(args.engine, args.engine_path)
    except Exception as exc:
        print(f"FB01_Converter: {exc}", file=sys.stderr)
        return 2

    model = "fb01" if args.direction == "to-fb01" else args.target_model
    command = [sys.executable, str(launcher), "-y", model,
               "-c", str(args.channel), "-o", args.offset]
    if args.check:
        command.append("-C")
    if args.split:
        command.append("-sp")
    else:
        command.append("-n")
    if args.engine_help:
        command.append("--help")
    else:
        command.extend([str(source), str(output)])

    print("Engine:", launcher)
    print("Direction:", args.direction)
    print("Command:", " ".join(command))
    before = set(output.parent.iterdir()) if output.parent.exists() else set()
    completed = subprocess.run(command, cwd=str(launcher.parent), check=False)
    if completed.returncode != 0:
        return completed.returncode
    if not args.engine_help:
        if args.split:
            created = [p for p in output.parent.iterdir()
                       if p.is_file() and p.suffix.lower() == output.suffix.lower()
                       and p not in before]
            if not created and not output.exists():
                print("TXconvert exited successfully but created no output patches.", file=sys.stderr)
                return 3
            for path in sorted(created):
                print("Output:", path)
        elif not output.exists():
            print("TXconvert exited successfully but did not create the requested output.", file=sys.stderr)
            return 3
        else:
            print("Output:", output)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
