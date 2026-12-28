#!/usr/bin/env python3
"""Compile, upload and launch the Flutter monitor on the RV1126B device."""

import argparse
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
BUILD = ROOT / "build" / "3.35.1"
SERIAL = "70cda24084a538fe"

STOP_OLD = (
    "mkdir -p /userdata/flutter-monitor && cd /userdata/flutter-monitor || exit 1; "
    "if test -f pid; then p=$(cat pid); "
    'if test "$(readlink /proc/$p/exe)" = "$PWD/monitor"; '
    'then kill "$p" || exit 1; sleep 1; fi; fi'
)
LAUNCH = (
    "cd /userdata/flutter-monitor || exit 1; "
    "chmod +x overlay monitor; export LD_LIBRARY_PATH=.; "
    "nohup ./monitor >app.log 2>&1 </dev/null & echo $! >pid; "
    "sleep 3; cat app.log; kill -0 $(cat pid) && ./overlay"
)


def run(cmd, error=None):
    try:
        subprocess.run(cmd, check=True)
    except (OSError, subprocess.CalledProcessError) as exc:
        if error is None:
            # Sub-script already reported its own error; avoid duplicate output.
            raise SystemExit(1 if isinstance(exc, OSError) else exc.returncode) from exc
        raise RuntimeError(error) from exc


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--serial",
        default=os.environ.get("ADB_SERIAL", SERIAL),
        help=f"adb device serial (default: {SERIAL})",
    )
    args = parser.parse_args()

    os.chdir(ROOT)
    run([sys.executable, str(ROOT / "kernel.py")])
    run([sys.executable, str(ROOT / "native.py")])

    adb = [os.environ.get("ADB", "adb"), "-s", args.serial]
    run(adb + ["shell", STOP_OLD], "Device unavailable")
    run(
        adb
        + [
            "push",
            str(BUILD / "overlay"),
            str(BUILD / "monitor"),
            str(BUILD / "kernel_blob.bin"),
            str(BUILD / "libflutter_engine.so"),
            str(BUILD / "icudtl.dat"),
            "/userdata/flutter-monitor/",
        ],
        "Upload failed",
    )
    run(adb + ["shell", LAUNCH], "Launch failed")


if __name__ == "__main__":
    try:
        main()
    except RuntimeError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        sys.exit(1)
