"""Wrap an already compiled unsigned Rooms app or validate an existing IPA."""
import argparse
from pathlib import Path, PurePosixPath
import plistlib
import os
import stat
import tempfile
from zipfile import ZIP_DEFLATED, ZipFile


def apple_metadata(name):
    return name.startswith("._") or name in {".DS_Store", "__MACOSX"}


def private_artifact(name):
    return (name.startswith(".env") or name in {"_CodeSignature", "Local.xcconfig"}
            or name.lower().endswith((".mobileprovision", ".p8", ".p12", ".cer", ".dsym")))


def validate(path):
    with ZipFile(path) as archive:
        seen, apps = set(), set()
        for entry in archive.infolist():
            name = entry.filename.rstrip("/")
            parts = PurePosixPath(name).parts
            if (not parts or parts[0] != "Payload" or "\\" in name
                    or "/".join(parts) != name or ".." in parts or name in seen
                    or any(apple_metadata(p) or private_artifact(p) for p in parts)
                    or stat.S_ISLNK(entry.external_attr >> 16)):
                raise ValueError("Unexpected archive member (path withheld)")
            if len(parts) > 1:
                if not parts[1].endswith(".app"):
                    raise ValueError("Unexpected Payload contents")
                apps.add(parts[1])
            seen.add(name)
        if len(apps) != 1 or archive.testzip() is not None:
            raise ValueError("Expected one intact app")
        root = "Payload/" + apps.pop()
        info = plistlib.loads(archive.read(root + "/Info.plist"))
        if info.get("CFBundleIdentifier") != "com.cubbiestream.kyro.rooms":
            raise ValueError("Not the official Rooms bundle")
        if root + "/" + info["CFBundleExecutable"] not in seen:
            raise ValueError("App executable missing")


def package(app, output):
    if not app.is_dir() or app.is_symlink() or app.suffix != ".app":
        raise ValueError("Expected a compiled .app directory")
    with tempfile.TemporaryDirectory(dir=output.parent) as scratch:
        candidate = Path(scratch) / "candidate.ipa"
        with ZipFile(candidate, "w", compression=ZIP_DEFLATED) as archive:
            for directory, dirs, files in os.walk(app):
                dirs[:] = sorted(d for d in dirs if not apple_metadata(d))
                for name in sorted(dirs + files):
                    if apple_metadata(name):
                        continue
                    item = Path(directory) / name
                    if item.is_symlink() or private_artifact(name):
                        raise ValueError("Unexpected app contents (path withheld)")
                    archive.write(item, Path("Payload") / item.relative_to(app.parent))
        validate(candidate)
        os.link(candidate, output)  # Atomic and refuses to replace an existing IPA.


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ipa", type=Path)
    parser.add_argument("--app", type=Path)
    args = parser.parse_args()
    if args.app:
        package(args.app, args.ipa)
    else:
        validate(args.ipa)
