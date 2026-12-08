import plistlib
from pathlib import Path
import runpy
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
    try:
        tool["package"](app, output)
    except FileExistsError:
        pass
    else:
        raise AssertionError("overwrote the existing archive")
    for bad in ["Payload/Fixture.app/._asset", "__MACOSX/file",
                "Payload/Fixture.app/embedded.mobileprovision", "Payload/Fixture.app/../escape"]:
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
print("Rooms packaging fixtures passed")
