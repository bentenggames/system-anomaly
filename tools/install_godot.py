#!/usr/bin/env python3
"""Install the Godot editor and (optionally) only the Web export templates.

Standard library only, so it works in CI and in a bare cloud container.

The official export template bundle (.tpz) is a ~1.3 GB zip containing every
platform. Web playtesting only needs a few MB of it, so this script reads the
remote zip's central directory with HTTP Range requests and downloads just the
entries it needs.

Usage:
    python3 tools/install_godot.py [--version 4.7.2] [--prefix /opt/godot]
                                   [--bin-link /usr/local/bin/godot]
                                   [--web-templates] [--no-editor]
"""
from __future__ import annotations

import argparse
import io
import os
import shutil
import stat
import sys
import urllib.request
import zipfile
from pathlib import Path

RELEASE_URL = "https://github.com/godotengine/godot/releases/download/{tag}/{name}"
WEB_TEMPLATE_FILES = (
    "web_nothreads_release.zip",
    "web_nothreads_debug.zip",
    "web_release.zip",
    "web_debug.zip",
)


class HttpRangeFile(io.RawIOBase):
    """Read-only, seekable file object backed by HTTP Range requests."""

    def __init__(self, url: str) -> None:
        super().__init__()
        self._pos = 0
        req = urllib.request.Request(url, headers={"Range": "bytes=0-0"})
        with urllib.request.urlopen(req, timeout=60) as resp:
            self.url = resp.geturl()  # follow GitHub's redirect once
            content_range = resp.headers.get("Content-Range", "")
        if "/" not in content_range:
            raise RuntimeError(f"Server does not support range requests: {url}")
        self._size = int(content_range.rsplit("/", 1)[1])

    def seekable(self) -> bool:
        return True

    def readable(self) -> bool:
        return True

    def tell(self) -> int:
        return self._pos

    def seek(self, offset: int, whence: int = io.SEEK_SET) -> int:
        if whence == io.SEEK_SET:
            self._pos = offset
        elif whence == io.SEEK_CUR:
            self._pos += offset
        elif whence == io.SEEK_END:
            self._pos = self._size + offset
        return self._pos

    def read(self, size: int = -1) -> bytes:
        if self._pos >= self._size:
            return b""
        end = self._size - 1 if size is None or size < 0 else min(self._pos + size, self._size) - 1
        req = urllib.request.Request(self.url, headers={"Range": f"bytes={self._pos}-{end}"})
        with urllib.request.urlopen(req, timeout=300) as resp:
            data = resp.read()
        self._pos += len(data)
        return data

    def readinto(self, buffer) -> int:  # type: ignore[override]
        data = self.read(len(buffer))
        buffer[: len(data)] = data
        return len(data)


def download(url: str, dest: Path) -> None:
    print(f"Downloading {url}")
    with urllib.request.urlopen(url, timeout=300) as resp, open(dest, "wb") as out:
        shutil.copyfileobj(resp, out)


def install_editor(version: str, prefix: Path, bin_link: Path | None) -> Path:
    tag = f"{version}-stable"
    name = f"Godot_v{tag}_linux.x86_64"
    binary = prefix / name
    if not binary.exists():
        prefix.mkdir(parents=True, exist_ok=True)
        archive = prefix / f"{name}.zip"
        download(RELEASE_URL.format(tag=tag, name=f"{name}.zip"), archive)
        with zipfile.ZipFile(archive) as zf:
            zf.extract(name, prefix)
        archive.unlink()
        binary.chmod(binary.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
    if bin_link is not None:
        bin_link.parent.mkdir(parents=True, exist_ok=True)
        if bin_link.is_symlink() or bin_link.exists():
            bin_link.unlink()
        bin_link.symlink_to(binary)
        print(f"Linked {bin_link} -> {binary}")
    return binary


def install_web_templates(version: str) -> Path:
    tag = f"{version}-stable"
    data_home = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local" / "share"))
    dest = data_home / "godot" / "export_templates" / f"{version}.stable"
    dest.mkdir(parents=True, exist_ok=True)
    wanted = ("version.txt",) + WEB_TEMPLATE_FILES
    if all((dest / f).exists() for f in wanted):
        print(f"Web templates already present in {dest}")
        return dest
    url = RELEASE_URL.format(tag=tag, name=f"Godot_v{tag}_export_templates.tpz")
    print(f"Reading template index from {url}")
    remote = io.BufferedReader(HttpRangeFile(url), buffer_size=1 << 20)
    with zipfile.ZipFile(remote) as zf:  # type: ignore[arg-type]
        for filename in wanted:
            member = f"templates/{filename}"
            print(f"  extracting {member}")
            with zf.open(member) as src, open(dest / filename, "wb") as out:
                shutil.copyfileobj(src, out)
    print(f"Installed web templates to {dest}")
    return dest


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--version", default="4.7.2")
    parser.add_argument("--prefix", default="/opt/godot", type=Path)
    parser.add_argument("--bin-link", default="/usr/local/bin/godot")
    parser.add_argument("--web-templates", action="store_true", help="also install Web export templates")
    parser.add_argument("--no-editor", action="store_true", help="skip the editor binary")
    args = parser.parse_args()

    if not args.no_editor:
        install_editor(args.version, args.prefix, Path(args.bin_link) if args.bin_link else None)
    if args.web_templates:
        install_web_templates(args.version)
    return 0


if __name__ == "__main__":
    sys.exit(main())
