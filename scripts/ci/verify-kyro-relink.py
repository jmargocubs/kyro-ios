#!/usr/bin/env python3
"""Check iOS recipient link evidence; never publish or copy private paths."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess


TARGETS = {
    "fribidi": re.compile(r"(?:^|[/\\])libfribidi\.a\([^()]+\)$"),
    # SwiftPM can pass a merged relocatable object for the entire package.
    "aether": re.compile(r"(?:^|[/\\])(?:AetherEngine\.o$|AetherEngine(?:[-_][\w-]+)?\.build[/\\]|libAetherEngine\.a\()"),
}
OBJECT = re.compile(r"^\[\s*(\d+)\]\s+(.+)$")
SYMBOL = re.compile(r"^0x([0-9A-Fa-f]+)\s+0x([0-9A-Fa-f]+)\s+\[\s*(\d+)\]\s+(.+)$")


def read_map(path, markers):
    objects, live = {}, {}
    section = None
    saw_live_symbols = False
    # ld may write raw bytes in unrelated local symbol names. Preserve them
    # without letting an unrelated symbol prevent verification of ASCII probes.
    with path.open(encoding="utf-8", errors="surrogateescape") as lines:
        for line in lines:
            line = line.rstrip("\n")
            if line in {"# Object files:", "# Sections:", "# Symbols:", "# Dead Stripped Symbols:"}:
                section = line
            elif section == "# Object files:" and (match := OBJECT.fullmatch(line)):
                index, obj = match.groups()
                if int(index) in objects:
                    raise ValueError("Duplicate object index in link map")
                objects[int(index)] = obj
            elif section == "# Symbols:" and (match := SYMBOL.fullmatch(line)):
                address, size, index, symbol = match.groups()
                if int(size, 16):
                    saw_live_symbols = True
                    if symbol in markers:
                        live.setdefault(symbol, []).append((int(address, 16), objects.get(int(index))))
    if not objects or not saw_live_symbols:
        raise ValueError("Missing objects or live symbols in link map")
    return objects, live


def archive_hash(path):
    digest = hashlib.sha256()
    with path.open("rb") as content:
        for block in iter(lambda: content.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def binary_symbols(binary):
    def tool(*args):
        return subprocess.run(["xcrun", *args, str(binary)], check=True,
                              encoding="utf-8", errors="surrogateescape", stdout=subprocess.PIPE).stdout

    if tool("lipo", "-archs").split() != ["arm64"]:
        raise ValueError("Expected thin arm64 recipient linker output")
    if not re.search(r"\bplatform\s+(?:IOS|2)\b", tool("otool", "-l"), re.IGNORECASE):
        raise ValueError("Expected an iOS device executable, not a simulator or Mac image")
    result = {}
    for line in tool("nm", "-nU").splitlines():
        if match := re.fullmatch(r"([0-9A-Fa-f]+)\s+\S\s+(.+)", line):
            address, symbol = match.groups()
            result.setdefault(symbol, set()).add(int(address, 16))
    return result


def verify(baseline, baseline_map, modified, modified_map, markers):
    if set(markers) != set(TARGETS) or len(set(markers.values())) != len(TARGETS):
        raise ValueError("Two distinct marker symbols are required")
    if any(not re.fullmatch(r"_kyro_recipient_[A-Za-z0-9_]+", value) for value in markers.values()):
        raise ValueError("Expected unique _kyro_recipient_ marker symbols")
    wanted = set(markers.values())
    base_objects, base_live = read_map(baseline_map, wanted)
    _, modified_live = read_map(modified_map, wanted)
    base_symbols, modified_symbols = binary_symbols(baseline), binary_symbols(modified)
    for name, symbol in markers.items():
        pattern = TARGETS[name]
        if not any(pattern.search(obj) for obj in base_objects.values()):
            raise ValueError(f"Baseline map does not show the {name} library")
        if symbol in base_live or symbol in base_symbols or symbol not in modified_symbols:
            raise ValueError(f"The {name} marker must be absent in baseline and present in modified output")
        sources = modified_live.get(symbol, [])
        if len(sources) != 1 or sources[0][1] is None or not pattern.search(sources[0][1]):
            raise ValueError(f"The live {name} marker does not come from the expected library object")
        if modified_symbols[symbol] != {sources[0][0]}:
            raise ValueError(f"The {name} marker address does not match the modified executable")
    return {"baseline_executable_sha256": archive_hash(baseline), "baseline_map_sha256": archive_hash(baseline_map),
            "modified_executable_sha256": archive_hash(modified), "modified_map_sha256": archive_hash(modified_map),
            "target": "ios-arm64", "library_markers": markers}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ("baseline", "baseline_map", "modified", "modified_map"):
        parser.add_argument(arg, type=Path)
    for name in TARGETS:
        parser.add_argument(f"--{name}", required=True)
    args = parser.parse_args()
    try:
        evidence = verify(args.baseline, args.baseline_map, args.modified, args.modified_map,
                          {name: getattr(args, name) for name in TARGETS})
    except (ValueError, OSError, subprocess.SubprocessError) as error:
        parser.exit(1, f"Relink verification failed: {error}\n")
    print(json.dumps(evidence, indent=2))
