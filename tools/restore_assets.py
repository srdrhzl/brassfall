"""Restore Brassfall art from a locally owned v16 Windows export. Requires ffmpeg."""
import argparse
import hashlib
from pathlib import Path, PurePosixPath
import re
import struct
import subprocess


def read_pack(executable):
    data = executable.read_bytes()
    if data[-4:] != b"GDPC":
        raise ValueError("Expected an embedded Godot resource pack")
    start = len(data) - 12 - struct.unpack_from("<Q", data, len(data) - 12)[0]
    if data[start:start+4] != b"GDPC":
        raise ValueError("Invalid pack header")
    base, directory = struct.unpack_from("<QQ", data, start+24)
    position = start + directory
    count, = struct.unpack_from("<I", data, position)
    position += 4
    entries = {}
    for _ in range(count):
        size, = struct.unpack_from("<I", data, position)
        position += 4
        name = data[position:position+size].rstrip(b"\0").decode()
        position += size
        offset, length = struct.unpack_from("<QQ", data, position)
        position += 36
        if base+offset+length > directory:
            raise ValueError("Invalid file offset")
        entries[name] = memoryview(data)[start+base+offset:start+base+offset+length]
    return entries


def destination(root, name):
    path = PurePosixPath(name)
    if path.is_absolute() or ".." in path.parts or "\\" in name or ":" in name:
        raise ValueError(name)
    if not (name.startswith("game/art/") or name == "docs/gece-vardiyasi.jpg"):
        raise ValueError(name)
    result = (root / path).resolve()
    if not result.is_relative_to(root):
        raise ValueError(name)
    result.parent.mkdir(parents=True, exist_ok=True)
    return result


def restore(executable, root):
    entries = read_pack(executable)
    manifest = Path(__file__).with_name("assets.sha256").read_text(encoding="utf-8-sig")
    for line in manifest.splitlines():
        digest, name = line.split(None, 1)
        body = entries[name]
        if hashlib.sha256(body).hexdigest() != digest:
            raise ValueError("Asset checksum mismatch: " + name)
        target = destination(root, name)
        if target.exists() and hashlib.sha256(target.read_bytes()).hexdigest() != digest:
            raise ValueError("Existing asset differs: " + name)
        if not target.exists():
            target.write_bytes(body)
    for name, setting in entries.items():
        if not name.endswith((".jpg.import", ".png.import")): continue
        target = destination(root, name.removesuffix(".import"))
        if target.exists(): continue
        key = re.search(rb'path="res://([^"]+\.ctex)"', setting)[1].decode()
        texture = bytes(entries[key])
        begin = texture.index(b"RIFF")
        size, = struct.unpack_from("<I", texture, begin+4)
        temporary = target.with_stem(target.stem+".restoring")
        try:
            subprocess.run(["ffmpeg","-loglevel","error","-y","-i","pipe:0","-frames:v","1","-q:v","2",str(temporary)],input=texture[begin:begin+8+size],check=True)
            temporary.replace(target)
        finally:
            temporary.unlink(missing_ok=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("executable", type=Path)
    parser.add_argument("--project", type=Path, default=Path(__file__).resolve().parents[1])
    args = parser.parse_args()
    restore(args.executable, args.project.resolve())
