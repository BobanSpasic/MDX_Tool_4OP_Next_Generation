#!/usr/bin/env python3
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
WRAPPER = ROOT / "tools" / "FB01_Converter" / "fb01_converter.py"


def main():
    with tempfile.TemporaryDirectory(prefix="fb01-wrapper-test-") as tmp:
        root = Path(tmp)
        fake = root / "txconvert.py"
        source = root / "input.syx"
        output = root / "output.syx"
        source.write_bytes(b"test input")
        fake.write_text(
            "import pathlib, sys\n"
            "args=sys.argv[1:]\n"
            "out=pathlib.Path(args[-1])\n"
            "target=out.parent / 'SplitVoice.syx' if '-sp' in args else out\n"
            "target.write_bytes(b'converted')\n"
            "print('FAKE_ENGINE_OK')\n",
            encoding="utf-8",
        )
        cmd = [
            sys.executable, str(WRAPPER), "to-fb01", str(source), str(output),
            "--engine-path", str(fake), "--channel", "2", "--check",
        ]
        result = subprocess.run(cmd, cwd=ROOT, text=True, capture_output=True)
        if result.returncode != 0:
            raise RuntimeError(result.stdout + result.stderr)
        if output.read_bytes() != b"converted":
            raise AssertionError("wrapper did not produce output")
        if "Direction: to-fb01" not in result.stdout:
            raise AssertionError("wrapper direction report missing")
        if "fb01" not in result.stdout or "-C" not in result.stdout:
            raise AssertionError("FB-01 mode/checksum flags were not passed")

        output.unlink()
        cmd = [
            sys.executable, str(WRAPPER), "from-fb01", str(source), str(output),
            "--engine-path", str(fake),
        ]
        result = subprocess.run(cmd, cwd=ROOT, text=True, capture_output=True)
        if result.returncode != 0:
            raise RuntimeError(result.stdout + result.stderr)
        if "tx81z" not in result.stdout:
            raise AssertionError("reverse conversion did not select TX81Z target")

        output.unlink()
        cmd = [
            sys.executable, str(WRAPPER), "to-4op", str(source), str(output),
            "--engine-path", str(fake), "--target-model", "v50",
        ]
        result = subprocess.run(cmd, cwd=ROOT, text=True, capture_output=True)
        if result.returncode != 0:
            raise RuntimeError(result.stdout + result.stderr)
        if "to-4op" not in result.stdout or "v50" not in result.stdout:
            raise AssertionError("generic source-to-4OP mode did not select the requested model")

        # Exercise the real bundled GPL engine in help mode. This verifies safe
        # extraction, the top-level launcher path, and its Python dependencies.
        cmd = [
            sys.executable, str(WRAPPER), "to-fb01", str(source), str(output),
            "--engine", "beta", "--engine-help",
        ]
        result = subprocess.run(cmd, cwd=ROOT, text=True, capture_output=True)
        if result.returncode != 0:
            raise RuntimeError(result.stdout + result.stderr)
        if "TXconvert" not in result.stdout + result.stderr:
            raise AssertionError("bundled TXconvert engine did not launch")

        split_output = root / "split" / "patch.syx"
        split_output.parent.mkdir()
        cmd = [
            sys.executable, str(WRAPPER), "to-fb01", str(source), str(split_output),
            "--engine-path", str(fake), "--split",
        ]
        result = subprocess.run(cmd, cwd=ROOT, text=True, capture_output=True)
        if result.returncode != 0:
            raise RuntimeError(result.stdout + result.stderr)
        if not (split_output.parent / "SplitVoice.syx").is_file():
            raise AssertionError("split output files were not recognized")
    print("FB01_Converter wrapper regression passed")


if __name__ == "__main__":
    main()
