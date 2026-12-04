#!/usr/bin/env python3
"""Extract a checksum-pinned Godot web export, never a source tree. No network."""
import hashlib
import re
import stat
import sys
import zipfile
from pathlib import Path

ALLOWED = {
    'index.html', 'index.js', 'index.pck', 'index.wasm', 'index.png',
    'index.audio.worklet.js', 'index.audio.position.worklet.js',
    'index.icon.png', 'index.apple-touch-icon.png',
    'Grau-Academy-Licenses.txt', 'SHA256SUMS',
}
REQUIRED = {'index.html', 'index.js', 'index.pck', 'index.wasm'}


def validate(archive, expected, destination):
    archive, destination = Path(archive), Path(destination)
    if not re.fullmatch(r'[0-9a-fA-F]{64}', expected):
        raise ValueError('SHA256 must be exactly 64 hexadecimal characters')
    digest = hashlib.file_digest(archive.open('rb'), 'sha256').hexdigest() if hasattr(hashlib, 'file_digest') else hashlib.sha256(archive.read_bytes()).hexdigest()
    if digest != expected.lower():
        raise ValueError('Compiled artifact SHA256 mismatch')
    if destination.exists():
        raise ValueError('Destination must not already exist; preserve prior artifacts')
    with zipfile.ZipFile(archive) as z:
        entries = z.infolist()
        names = [e.filename for e in entries]
        if len(names) != len(set(names)) or not REQUIRED.issubset(names):
            raise ValueError('Duplicate or missing export files')
        if any(n not in ALLOWED for n in names):
            raise ValueError('Only explicit web export files are permitted, no source/raw assets')
        if sum(e.file_size for e in entries) > 200 * 1024 * 1024:
            raise ValueError('Export exceeds expected total size')
        for e in entries:
            mode = (e.external_attr >> 16) & 0xFFFF
            if e.is_dir() or stat.S_ISLNK(mode) or e.flag_bits & 1 or e.file_size > 100 * 1024 * 1024:
                raise ValueError('Directory, symlink, encrypted, or oversized entry')
        html = z.read('index.html').decode('utf-8')
        if 'REVIEW ONLY' in html or 'ability_review' in html or 'ability-preview' in html:
            raise ValueError('Review fixture must never be published')
        if not z.read('index.wasm').startswith(b'\x00asm') or not z.read('index.pck').startswith(b'GDPC'):
            raise ValueError('Expected compiled Godot PCK and WebAssembly')
        # Validate everything before writing; exact archive bytes are preserved.
        blobs = {n: z.read(n) for n in names}
    destination.mkdir(parents=True)
    for name, body in blobs.items():
        (destination / name).write_bytes(body)
    print(f'Validated {len(blobs)} compiled files; archive SHA256 {digest}')


if __name__ == '__main__':
    if len(sys.argv) != 4:
        raise SystemExit('Usage: validate-prebuilt-web.py ZIP SHA256 NEW_OUTPUT_DIR')
    validate(*sys.argv[1:])
