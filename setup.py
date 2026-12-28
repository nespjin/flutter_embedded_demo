#!/usr/bin/env python3
"""Download Flutter SDK / engine / Zig toolchain for build/3.35.1."""

import os
import stat
import subprocess
import sys
import tarfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
BUILD = ROOT / "build" / "3.35.1"
WINDOWS = sys.platform == "win32"

HASH = "1e9a811bf8e70466596bcf0ea3a8b5adb5f17f7f"
BASE = f"https://storage.googleapis.com/flutter_infra_release/flutter/{HASH}"

ARCHIVES = {
    "0.zip": (
        f"{BASE}/dart-sdk-windows-x64.zip"
        if WINDOWS
        else f"{BASE}/dart-sdk-linux-x64.zip"
    ),
    "1.zip": (
        f"{BASE}/windows-x64/artifacts.zip"
        if WINDOWS
        else f"{BASE}/linux-x64/artifacts.zip"
    ),
    "2.zip": f"{BASE}/flutter_patched_sdk.zip",
    "zig.zip": (
        "https://ziglang.org/download/0.13.0/zig-windows-x86_64-0.13.0.zip"
        if WINDOWS
        else "https://ziglang.org/download/0.13.0/zig-linux-x86_64-0.13.0.tar.xz"
    ),
    "engine.tar.xz": (
        "https://github.com/ardera/flutter-ci/releases/download/"
        f"engine%2F{HASH}/engine-aarch64-generic-debug.tar.xz"
    ),
    "embedder.h": (
        "https://raw.githubusercontent.com/flutter/flutter/3.35.1/"
        "engine/src/flutter/shell/platform/embedder/embedder.h"
    ),
}


def run(cmd, error):
    try:
        subprocess.run(cmd, check=True)
    except (OSError, subprocess.CalledProcessError) as exc:
        raise RuntimeError(f"{error}: {' '.join(str(c) for c in cmd)}") from exc


def extract_zip(archive, dest):
    with zipfile.ZipFile(archive) as zf:
        zf.extractall(dest)
        # zipfile does not restore Unix permission bits; Dart/Zig binaries
        # need their executable bit on Linux/macOS.
        if os.name == "posix":
            for info in zf.infolist():
                mode = info.external_attr >> 16
                if stat.S_ISREG(mode):
                    path = dest / info.filename
                    if path.exists():
                        path.chmod(stat.S_IMODE(mode))


def extract_tar(archive, dest):
    with tarfile.open(archive, "r:*") as tf:
        if sys.version_info >= (3, 12):
            tf.extractall(dest, filter="data")
        else:
            tf.extractall(dest)


def main():
    BUILD.mkdir(parents=True, exist_ok=True)
    for name, url in ARCHIVES.items():
        target = BUILD / name
        if not target.exists():
            part = BUILD / f"{name}.part"
            # Python's subprocess calls curl.exe directly on Windows, so there
            # is no PowerShell alias for Invoke-WebRequest to worry about.
            run(
                [
                    "curl",
                    "-fLsS",
                    "--retry",
                    "3",
                    "--retry-all-errors",
                    url,
                    "-o",
                    str(part),
                ],
                name,
            )
            part.replace(target)
        if name == "embedder.h":
            continue
        try:
            # Detect format by content, not extension: on Linux the Zig archive
            # is a .tar.xz even though it keeps the original 'zig.zip' name.
            if zipfile.is_zipfile(target):
                extract_zip(target, BUILD)
            else:
                extract_tar(target, BUILD)
        except (OSError, zipfile.BadZipFile, tarfile.TarError) as exc:
            raise RuntimeError(f"{name}: {exc}") from exc


if __name__ == "__main__":
    try:
        main()
    except RuntimeError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        sys.exit(1)
