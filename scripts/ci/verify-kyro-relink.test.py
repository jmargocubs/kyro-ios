import runpy
from pathlib import Path
import re
import subprocess
import tempfile


verify = runpy.run_path(str(Path(__file__).with_name("verify-kyro-relink.py")))["verify"]
markers = {"fribidi": "_kyro_recipient_fribidi_fixture", "aether": "_kyro_recipient_aether_fixture"}


def build(root, marked=False, merged_aether=False):
    root.mkdir()
    libraries, main = [], []
    names = {"fribidi": "libfribidi.a", "aether": "libAetherEngine.a"}
    clang = ["xcrun", "--sdk", "iphoneos", "clang", "-arch", "arm64", "-miphoneos-version-min=18.0"]
    for name, library_name in names.items():
        symbol = markers[name][1:] if marked else f"upstream_{name}"
        main.append(f"extern int {symbol}(void);")
        merged = name == "aether" and merged_aether
        obj, library = root / ("AetherEngine.o" if merged else f"{name}.o"), root / library_name
        subprocess.run([*clang, "-x", "c", "-c", "-", "-o", str(obj)],
                       input=f"int {symbol}(void) {{ return 1; }}", text=True, check=True)
        if not merged:
            subprocess.run(["xcrun", "libtool", "-static", "-o", str(library), str(obj)], check=True)
        libraries.append(str(obj if merged else library))
    calls = "+".join(f"{markers[name][1:] if marked else f'upstream_{name}'}()" for name in names)
    binary, link_map = root / "Silo", root / "link.map"
    subprocess.run([*clang, "-x", "c", "-", "-x", "none", *libraries,
                    f"-Wl,-map,{link_map}", "-Wl,-dead_strip", "-o", str(binary)],
                   input="\n".join(main) + f"\nint main(void) {{ return {calls}; }}", text=True, check=True)
    return binary, link_map


with tempfile.TemporaryDirectory() as scratch:
    root = Path(scratch)
    base, base_map = build(root / "base")
    changed, changed_map = build(root / "changed", marked=True)
    evidence = verify(base, base_map, changed, changed_map, markers)
    assert evidence["target"] == "ios-arm64"
    assert evidence["baseline_executable_sha256"] != evidence["modified_executable_sha256"]
    merged_base, merged_base_map = build(root / "merged-base", merged_aether=True)
    merged_changed, merged_changed_map = build(root / "merged-changed", marked=True, merged_aether=True)
    assert verify(merged_base, merged_base_map, merged_changed, merged_changed_map, markers)["target"] == "ios-arm64"
    raw_map = root / "raw-symbol.map"
    raw_map.write_bytes(changed_map.read_bytes().replace(b"# Symbols:\n", b"# Symbols:\n0x5000\t0x01\t[  1]\t\xffraw_symbol\n", 1))
    assert verify(base, base_map, changed, raw_map, markers)["target"] == "ios-arm64"
    plain_map = changed_map.read_text()
    for invalid_map, invalid_base, message in [
        (changed_map, changed, "absent in baseline"),
        (root / "wrong-library.map", base, "expected library object"),
        (root / "wrong-address.map", base, "address does not match"),
        (root / "dead.map", base, "expected library object"),
    ]:
        if invalid_map.name == "wrong-library.map":
            invalid_map.write_text(plain_map.replace("libfribidi.a", "libSomeoneElse.a"))
        elif invalid_map.name == "wrong-address.map":
            invalid_map.write_text(re.sub(r"^0x[0-9A-Fa-f]+(?=.*_kyro_recipient_fribidi_fixture$)",
                                          "0x1234", plain_map, flags=re.MULTILINE))
        elif invalid_map.name == "dead.map":
            invalid_map.write_text(plain_map.replace("# Symbols:", "# Dead Stripped Symbols:"))
            message = "Missing objects or live symbols"
        try:
            verify(invalid_base, base_map, changed, invalid_map, markers)
        except ValueError as error:
            assert message in str(error), error
        else:
            raise AssertionError("accepted invalid relink evidence")
print("Kyro relink verifier: both arm64 iOS library layouts and four negative cases passed")
