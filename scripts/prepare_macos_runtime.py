#!/usr/bin/env python3
"""Bootstrap Flutter 3.47's generated Swift package for the Apple runtime.

Run after flutter pub get and before flutter build macos --no-pub. Only touches
ignored Flutter-generated metadata, never a dependency's Package.swift.
"""
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
manifest = root / 'macos/Flutter/ephemeral/Packages/FlutterGeneratedPluginSwiftPackage/Package.swift'
if not manifest.exists():
    raise SystemExit('Run flutter pub get before preparing the macOS runtime.')
text = manifest.read_text()
match = re.search(r'\.macOS\("(\d+)\.(\d+)"\)', text)
if not match:
    raise SystemExit('Cannot locate the generated macOS deployment target.')
if tuple(map(int, match.groups())) < (14, 0):
    text = text[:match.start()] + '.macOS("14.0")' + text[match.end():]
    manifest.write_text(text)
print('Generated macOS package is ready for the native runtime (14.0+).')
