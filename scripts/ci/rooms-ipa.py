"""Wrap an already compiled unsigned Rooms app or validate an existing IPA."""
import argparse
from pathlib import Path, PurePosixPath
import plistlib
import os
import shutil
import stat
import subprocess
import tempfile
from zipfile import ZIP_DEFLATED, ZipFile


AETHER_MEDIA = ("avcodec", "avfilter", "avformat", "avutil", "dav1d",
                "swresample", "swscale", "zimg", "zvbi")


def apple_tool(*args):
    return subprocess.run(args, capture_output=True, text=True,
                          env={**os.environ, "LC_ALL": "C"})


def normalize_aether_signatures(staged_app):
    """Remove stale vendor ad-hoc signatures from known flat iOS frameworks only."""
    frameworks = staged_app / "Frameworks"
    if frameworks.is_symlink():
        raise ValueError("Unexpected Frameworks symlink")
    for component in AETHER_MEDIA:
        name = "AetherLib" + component
        framework = frameworks / (name + ".framework")
        seal = framework / "_CodeSignature"
        if not seal.exists() and not seal.is_symlink():
            continue
        binary, info, resources = framework / name, framework / "Info.plist", seal / "CodeResources"
        if (any(path.is_symlink() for path in (framework, binary, info, seal, resources))
                or not binary.is_file() or not info.is_file() or not seal.is_dir()
                or not resources.is_file() or set(seal.iterdir()) != {resources}):
            raise ValueError(f"Unexpected signature layout in {name}")
        with info.open("rb") as stream:
            metadata = plistlib.load(stream)
        if (metadata.get("CFBundleIdentifier") != "com.aetherengine." + name
                or metadata.get("CFBundleExecutable") != name):
            raise ValueError(f"Unexpected framework identity in {name}")
        display = apple_tool("/usr/bin/codesign", "-dv", str(framework))
        verify = apple_tool("/usr/bin/codesign", "--verify", "--strict", str(framework))
        if (display.returncode != 0 or "Signature=adhoc" not in display.stderr.splitlines()
                or verify.returncode == 0 or "a sealed resource is missing or invalid" not in verify.stderr):
            raise ValueError(f"Expected an obsolete ad-hoc resource seal in {name}")
        removed = apple_tool("/usr/bin/codesign", "--remove-signature", str(framework))
        if removed.returncode != 0:
            raise ValueError(f"Could not remove obsolete signature from {name}")
        display = apple_tool("/usr/bin/codesign", "-dv", str(framework))
        commands = apple_tool("/usr/bin/xcrun", "otool", "-l", str(binary))
        if (display.returncode == 0 or "code object is not signed at all" not in display.stderr
                or commands.returncode != 0 or "LC_CODE_SIGNATURE" in commands.stdout):
            raise ValueError(f"Signature remains in {name}")
        # codesign removes CodeResources but leaves its now-empty directory.
        # Never recursively remove unexpected contents.
        if seal.is_dir():
            seal.rmdir()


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


def package(app, output, normalize_signatures=False):
    if not app.is_dir() or app.is_symlink() or app.suffix != ".app":
        raise ValueError("Expected a compiled .app directory")
    with tempfile.TemporaryDirectory(dir=output.parent) as scratch:
        candidate = Path(scratch) / "candidate.ipa"
        if normalize_signatures:
            staged_app = Path(scratch) / app.name
            shutil.copytree(app, staged_app, symlinks=True)
            normalize_aether_signatures(staged_app)
            app = staged_app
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
    parser.add_argument("--normalize-aether-signatures", action="store_true",
                        help="remove known obsolete vendor ad-hoc seals in a disposable app copy")
    args = parser.parse_args()
    if args.app:
        package(args.app, args.ipa, normalize_signatures=args.normalize_aether_signatures)
    else:
        if args.normalize_aether_signatures:
            parser.error("--normalize-aether-signatures requires --app")
        validate(args.ipa)
