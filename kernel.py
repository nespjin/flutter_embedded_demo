#!/usr/bin/env python3
"""Compile lib/main.dart into kernel_blob.bin via frontend_server_aot."""

import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
BUILD = ROOT / "build" / "3.35.1"
WINDOWS = sys.platform == "win32"


def main():
    runtime = BUILD / "dart-sdk" / "bin" / (
        "dartaotruntime.exe" if WINDOWS else "dartaotruntime"
    )
    cmd = [
        str(runtime),
        str(BUILD / "frontend_server_aot.dart.snapshot"),
        "--sdk-root",
        str(BUILD / "flutter_patched_sdk") + "/",
        "--target=flutter",
        "--output-dill",
        str(BUILD / "kernel_blob.bin"),
        str(ROOT / "lib" / "main.dart"),
    ]
    try:
        subprocess.run(cmd, check=True)
    except (OSError, subprocess.CalledProcessError) as exc:
        raise RuntimeError("Flutter compilation failed") from exc


if __name__ == "__main__":
    try:
        main()
    except RuntimeError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        sys.exit(1)
