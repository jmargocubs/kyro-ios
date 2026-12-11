import hashlib
import json
from pathlib import Path
import runpy
from tempfile import TemporaryDirectory
from types import SimpleNamespace
from unittest.mock import patch


tool = runpy.run_path(str(Path(__file__).with_name("stage-kyro-source.py")))
with TemporaryDirectory() as scratch:
    base = Path(scratch)
    root, overlay = base / "original", base / "overlay"
    root.mkdir()
    overlay.mkdir()
    (root / "LICENSE").write_text("Fixture license")
    (root / "Fixture.json").write_text('{"state":"original"}')
    (overlay / "Fixture.json").write_text('{"state":"synthetic"}')
    allowlist = base / "allowlist.txt"
    allowlist.write_text("LICENSE\noverlay:Fixture.json\n")
    staged = base / "source"
    assert tool["stage"](root, allowlist, staged, overlay) == 2
    inventory = json.loads((staged / "KYRO-SOURCE-INVENTORY.json").read_text())
    assert inventory[0]["overlay"] and len(inventory[0]["sha256"]) == 64
    assert (staged / "Fixture.json").read_bytes() == (overlay / "Fixture.json").read_bytes()
    (root / "symlink").symlink_to(overlay, target_is_directory=True)
    for invalid in ["../LICENSE", ".git/config", "Signing/Local.xcconfig", "symlink/Fixture.json",
                    "LICENSE\nlicense", "Fixture.json\noverlay:Fixture.json"]:
        allowlist.write_text(invalid + "\n")
        try:
            tool["stage"](root, allowlist, base / "invalid", overlay)
        except ValueError:
            assert not (base / "invalid").exists()
        else:
            raise AssertionError("accepted an unsafe source inventory")

    allowlist.write_text("LICENSE\n")
    reviewed = base / "reviewed.json"
    reviewed.write_text(json.dumps([{
        "path": "LICENSE", "rule": "fixture-rule",
        "sha256": hashlib.sha256(b"Fixture license").hexdigest(),
        "reason": "The scanner matched non-sensitive fixture prose",
    }]))

    def fake_scan(args):
        report = Path(args[args.index("--report-path") + 1])
        report.write_text(json.dumps([{
            "File": str(Path(args[-1]) / "LICENSE"), "StartLine": 1, "EndLine": 1, "RuleID": "fixture-rule",
        }]))
        return SimpleNamespace(returncode=1)

    with patch("subprocess.run", side_effect=fake_scan):
        assert tool["stage"](root, allowlist, base / "reviewed", reviewed_findings=reviewed) == 1
        (root / "LICENSE").write_text("Different unreviewed content")
        try:
            tool["stage"](root, allowlist, base / "unreviewed", reviewed_findings=reviewed)
        except ValueError as error:
            assert "1 unreviewed findings" in str(error)
            assert not (base / "unreviewed").exists()
        else:
            raise AssertionError("a prior decision suppressed changed input")
print("Kyro source staging fixtures passed")
