#!/usr/bin/env python3
"""Cross-compile monitor and overlay for aarch64-linux-gnu with Zig."""

import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
BUILD = ROOT / "build" / "3.35.1"
WINDOWS = sys.platform == "win32"


def run(cmd, error):
    try:
        subprocess.run(cmd, check=True)
    except (OSError, subprocess.CalledProcessError) as exc:
        raise RuntimeError(error) from exc


def main():
    os.environ["ZIG_GLOBAL_CACHE_DIR"] = str(ROOT / "build" / "cache")
    os.environ["ZIG_LOCAL_CACHE_DIR"] = str(ROOT / "build" / "local")

    zig_dir = "zig-windows-x86_64-0.13.0" if WINDOWS else "zig-linux-x86_64-0.13.0"
    zig = BUILD / zig_dir / ("zig.exe" if WINDOWS else "zig")

    run(
        [
            str(zig),
            "cc",
            "-target",
            "aarch64-linux-gnu.2.31",
            "-O2",
            "-rdynamic",
            "-I",
            str(BUILD),
            str(ROOT / "runner.c"),
            "-L",
            str(BUILD),
            "-lflutter_engine",
            "-lc",
            "-o",
            str(BUILD / "monitor"),
        ],
        "native build failed",
    )
    run(
        [
            str(zig),
            "cc",
            "-target",
            "aarch64-linux-gnu.2.31",
            "-O2",
            str(ROOT / "overlay.c"),
            "-o",
            str(BUILD / "overlay"),
        ],
        "overlay build failed",
    )


if __name__ == "__main__":
    try:
        main()
    except RuntimeError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        sys.exit(1)
