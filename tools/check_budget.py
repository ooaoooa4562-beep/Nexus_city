"""Enforce source-art and release size limits and inspect both native packages."""
import argparse
import hashlib
import struct
import zipfile
from pathlib import Path

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument("--release", type=Path)
args = parser.parse_args()
assets = [p for p in (root/"game/assets").rglob("*") if p.is_file() and p.suffix != ".import"]
total = sum(p.stat().st_size for p in assets)
print(f"Original art and audio: {total:,} bytes in {len(assets)} files")
if total > 8_000_000:
    raise SystemExit("Original asset budget exceeded")
if args.release:
    folder = args.release
    files = [folder/"NEXUS-CITY.exe",folder/"NEXUS-CITY.apk"]
    hashes = []
    for p in files:
        size = p.stat().st_size
        if not 0 < size <= 500_000_000:
            raise SystemExit(f"Invalid distribution size: {p}")
        with p.open("rb") as stream:
            digest = hashlib.file_digest(stream, "sha256").hexdigest()
        print(f"{p.name}: {size:,} bytes  sha256 {digest}")
        hashes.append(f"{digest}  {p.name}\n")
    with files[0].open("rb") as f:
        if f.read(2) != b"MZ": raise SystemExit("Missing DOS header")
        f.seek(60)
        offset, = struct.unpack("<I", f.read(4))
        f.seek(offset)
        if f.read(6) != b"PE\0\0\x64\x86": raise SystemExit("Not an AMD64 Windows executable")
        f.seek(-4,2)
        if f.read()!=b"GDPC": raise SystemExit("Missing embedded Godot project")
    with zipfile.ZipFile(files[1]) as apk:
        names = set(apk.namelist())
        required = {"AndroidManifest.xml","classes.dex","assets/project.binary",
                    "lib/arm64-v8a/libgodot_android.so","lib/armeabi-v7a/libgodot_android.so","lib/x86_64/libgodot_android.so"}
        if required-names: raise SystemExit(f"Missing APK entries: {sorted(required-names)}")
        bad = apk.testzip()
        if bad: raise SystemExit(f"Corrupt APK entry: {bad}")
    (folder/"SHA256SUMS.txt").write_text("".join(hashes),encoding="ascii")
