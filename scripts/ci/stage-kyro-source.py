#!/usr/bin/env python3
"""Copy explicitly reviewed app inputs into a fresh local source-review tree."""

import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import shutil
import subprocess
import sys
import tempfile
import unicodedata


ROOT = Path(__file__).resolve().parents[2]
PRIVATE_NAMES = {".git", ".dev-bridge", ".t3", "artifacts", "deriveddata", "local.xcconfig",
                 "_codesignature", "keychain", "credentials", "build"}
PRIVATE_SUFFIXES = (".p8", ".p12", ".cer", ".mobileprovision", ".keychain", ".keychain-db",
                    ".ipa", ".xcarchive", ".sqlite", ".sqlite3", ".db", ".m3u", ".m3u8")


def checked_path(name):
    path = PurePosixPath(name)
    if (not path.parts or path.is_absolute() or str(path) != name or "\\" in name
            or any(ord(c) < 32 for c in name)
            or any(part.casefold() in PRIVATE_NAMES or part == ".." or part.casefold().startswith(".env")
                   or part.casefold().endswith(PRIVATE_SUFFIXES) for part in path.parts)):
        raise ValueError("Source list contains a prohibited path (withheld)")
    return path


def resolve_member(root, path):
    member = root
    for part in path.parts:
        member = member / part
        if member.is_symlink():
            raise ValueError("Source list references a symlink (withheld)")
    if not member.is_file():
        raise ValueError(f"Approved input is not a regular file: {path}")
    return member


def stage(root, allowlist, destination, overlay=None, reviewed_findings=None):
    if destination.exists() or destination.is_symlink():
        raise FileExistsError("Choose a fresh staging directory")
    entries = []
    seen = set()
    for line in allowlist.read_text().splitlines():
        if not line or line.startswith("#"):
            continue
        use_overlay = line.startswith("overlay:")
        path = checked_path(line.removeprefix("overlay:"))
        identity = unicodedata.normalize("NFC", str(path)).casefold()
        if identity in seen or identity == "kyro-source-inventory.json":
            raise ValueError("Duplicate, case-colliding or reserved source path")
        if use_overlay and overlay is None:
            raise ValueError("The source list needs a generated overlay")
        entries.append((path, resolve_member(overlay if use_overlay else root, path), use_overlay))
        seen.add(identity)
    if not entries:
        raise ValueError("Empty source inventory")

    with tempfile.TemporaryDirectory(dir=destination.parent) as scratch:
        tree = Path(scratch) / "app"
        tree.mkdir()
        inventory = []
        for path, member, use_overlay in sorted(entries):
            target = tree / path
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(member, target)
            target.chmod(0o755 if member.stat().st_mode & 0o111 else 0o644)
            with target.open("rb") as data:
                digest = hashlib.file_digest(data, "sha256").hexdigest()
            inventory.append({"path": str(path), "sha256": digest, "overlay": use_overlay})
        report = Path(scratch) / "scan.json"
        scanner = subprocess.run(["gitleaks", "dir", "--no-banner", "--redact=100",
                                  "--report-format=json", "--report-path", str(report), str(tree)])
        if scanner.returncode:
            findings = json.loads(report.read_text()) if report.is_file() else []
            if scanner.returncode != 1 or not findings:
                raise ValueError("Source scanner failed; no review tree was produced")
            known = set()
            if reviewed_findings:
                for item in json.loads(reviewed_findings.read_text()):
                    if not item.get("reason"):
                        raise ValueError("Each reviewed finding needs a reason")
                    known.add((item["path"], item["rule"], item["sha256"]))
            unresolved = 0
            for item in findings:
                member = Path(item["File"])
                relative = member.relative_to(tree) if member.is_absolute() else member
                lines = resolve_member(tree, checked_path(relative.as_posix())).read_bytes().splitlines()
                matched = b"\n".join(lines[item["StartLine"] - 1:item["EndLine"]])
                identity = (relative.as_posix(), item["RuleID"], hashlib.sha256(matched).hexdigest())
                if identity not in known:
                    print(f"{relative}:{item['StartLine']} {item['RuleID']}", file=sys.stderr)
                    unresolved += 1
            if unresolved:
                raise ValueError(f"{unresolved} unreviewed findings; no review tree was produced")
            print(f"All {len(findings)} findings match reviewed file/rule/content hashes")
        (tree / "KYRO-SOURCE-INVENTORY.json").write_text(json.dumps(inventory, indent=2) + "\n")
        tree.rename(destination)
    return len(entries)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("allowlist", type=Path, help="exact paths, with overlay:path for replacements")
    parser.add_argument("destination", type=Path)
    parser.add_argument("--overlay", type=Path)
    parser.add_argument("--reviewed-findings", type=Path, help="exact-content false-positive decisions, not rule exclusions")
    args = parser.parse_args()
    try:
        count = stage(ROOT, args.allowlist, args.destination.absolute(), args.overlay, args.reviewed_findings)
    except (ValueError, OSError) as error:
        parser.exit(1, f"{error}\n")
    print(f"Staged {count} files locally. The redacted scan does not attest asset rights or a recipient rebuild.")
