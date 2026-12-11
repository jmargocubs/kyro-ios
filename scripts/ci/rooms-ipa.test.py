import plistlib
from pathlib import Path
import runpy
import subprocess
import sys
from tempfile import TemporaryDirectory
from zipfile import ZipFile

tool = runpy.run_path(str(Path(__file__).with_name("rooms-ipa.py")))
with TemporaryDirectory() as scratch:
    root = Path(scratch)
    app = root / "Fixture.app"
    app.mkdir()
    (app / "Info.plist").write_bytes(plistlib.dumps({
        "CFBundleIdentifier": "com.cubbiestream.kyro.rooms",
        "CFBundleExecutable": "Fixture",
        "CFBundleShortVersionString": "1.0.166",
        "CFBundleVersion": "22",
        "MinimumOSVersion": "18.0",
    }))
    (app / "Fixture").write_bytes(b"fake executable")
    (app / "asset").write_bytes(b"legitimate resource")
    (app / "._asset").write_bytes(b"metadata")
    (app / ".DS_Store").write_bytes(b"metadata")
    output = root / "fixture.zip"
    tool["package"](app, output)
    with ZipFile(output) as archive:
        assert archive.read("Payload/Fixture.app/asset") == b"legitimate resource"
        assert not any("._asset" in name or ".DS_Store" in name for name in archive.namelist())
    for version, build in [("1.0.167", "22"), ("1.0.166", "23")]:
        try:
            tool["verify_release"](output, version, build)
        except ValueError as error:
            assert "Unexpected Kyro version, build, or minimum iOS" in str(error)
        else:
            raise AssertionError("verified the wrong version or build")
    try:
        tool["package"](app, output)
    except FileExistsError:
        pass
    else:
        raise AssertionError("overwrote the existing archive")
    for bad in ["Payload/Fixture.app/._asset", "__MACOSX/file",
                "Payload/Fixture.app/embedded.mobileprovision", "Payload/Fixture.app/../escape",
                "Payload/Fixture.app/Frameworks/AetherLibavcodec.framework/_CodeSignature/CodeResources"]:
        candidate = root / "bad.zip"
        candidate.write_bytes(output.read_bytes())
        with ZipFile(candidate, "a") as archive:
            archive.writestr(bad, b"unexpected")
        try:
            tool["validate"](candidate)
        except ValueError:
            pass
        else:
            raise AssertionError("accepted contaminated archive")

    if sys.platform == "darwin":
        framework = app / "Frameworks/AetherLibavcodec.framework"
        framework.mkdir(parents=True)
        binary = framework / "AetherLibavcodec"
        info = plistlib.dumps({"CFBundleIdentifier": "com.aetherengine.AetherLibavcodec",
                               "CFBundleExecutable": binary.name, "CFBundlePackageType": "FMWK"})
        (framework / "Info.plist").write_bytes(info)
        (framework / "PrivacyInfo.xcprivacy").write_bytes(plistlib.dumps({}))
        header = framework / "header.txt"
        header.write_text("resource signed before embedding")
        subprocess.run(["/usr/bin/xcrun", "--sdk", "iphoneos", "clang", "-arch", "arm64",
                        "-miphoneos-version-min=18.0", "-dynamiclib", "-x", "c", "-", "-o", str(binary)],
                       input="int kyro_fixture(void) { return 15; }", text=True, check=True)
        (app / "Fixture").write_bytes(binary.read_bytes())
        subprocess.run(["/usr/bin/codesign", "--force", "--sign", "-", str(framework)],
                       capture_output=True, check=True)
        unsigned = root / "normalized.zip"
        try:
            tool["package"](app, unsigned, normalize_signatures=True)
        except ValueError as error:
            assert "Expected an obsolete ad-hoc resource seal" in str(error)
        else:
            raise AssertionError("removed a valid signature")
        header.unlink()  # Reproduce the stale resource seal Xcode left in the archive.
        original = binary.read_bytes()
        foreign = framework / "_CodeSignature/unexpected"
        foreign.write_text("not signature material")
        try:
            tool["package"](app, unsigned, normalize_signatures=True)
        except ValueError as error:
            assert "Unexpected signature layout" in str(error)
        else:
            raise AssertionError("deleted unknown seal contents")
        foreign.unlink()
        try:
            tool["package"](app, unsigned)
        except ValueError:
            pass
        else:
            raise AssertionError("accepted a stale seal without normalization")
        evidence = tool["package"](app, unsigned, normalize_signatures=True, release=("1.0.166", "22"))
        assert evidence["executables_verified"] == 2 and evidence["size_bytes"] == unsigned.stat().st_size
        assert tool["verify_release"](unsigned, "1.0.166", "22") == evidence
        assert binary.read_bytes() == original and (framework / "_CodeSignature/CodeResources").is_file()
        prefix = f"Payload/Fixture.app/Frameworks/{framework.name}"
        with ZipFile(unsigned) as archive:
            assert archive.read(f"{prefix}/Info.plist") == info
            assert archive.read(f"{prefix}/PrivacyInfo.xcprivacy") == plistlib.dumps({})
            binary_copy = root / binary.name
            binary_copy.write_bytes(archive.read(f"{prefix}/{binary.name}"))
            subprocess.run(["/usr/bin/xcrun", "lipo", "-verify_arch", "arm64", str(binary_copy)], check=True)
            assert "LC_CODE_SIGNATURE" not in subprocess.check_output(
                ["/usr/bin/xcrun", "otool", "-l", str(binary_copy)], text=True)
print("Rooms packaging fixtures passed")
