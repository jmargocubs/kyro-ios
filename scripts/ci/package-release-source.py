#!/usr/bin/env python3
"""Archive a release's tracked app and pinned SwiftLibass rebuild sources."""

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tarfile
import tempfile
from urllib.parse import urlparse
from urllib.request import urlopen


ROOT = Path(__file__).resolve().parents[2]
RESOLVED = "iosApp/Silo.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
KYRO_ENGINE = "f470d8dc610537929c83ef31877287e9d2ad9d28"
KYRO_ENGINE_PATCHES = ("aether-audio-only-pcm.patch", "aether-musicchoice-video.patch")
KYRO_ENGINE_PATCH_FILES = (
    "Sources/AetherEngine/Audio/Tap/AudioOnlyTapReader.swift",
    "Sources/AetherEngine/Audio/MetadataVideoTap.swift",
)
KYRO_MEDIA_BUILDER = "9c87af0231fd1403654c14a0e867fe8aa43c5bea"
# Revisions recorded in FFmpegBuild's BUILD-INFO.txt, not inferred from version strings.
# The VideoLAN GitHub mirror exposes the same immutable dav1d commit.
KYRO_MEDIA_INPUTS = (
    ("FFmpeg", "n8.1.3", "https://github.com/FFmpeg/FFmpeg", "1041abdc962f4cc4f394aa8de9dc5236c0c3b9e7"),
    ("dav1d", "1.5.4", "https://github.com/videolan/dav1d", "54706fc6bc0cdecab7e9593974a4039cc038fca7"),
    ("zimg", "release-3.0.6", "https://github.com/sekrit-twc/zimg", "f819b14e8f39d1282400b0d9543e8ef73c1b2bbd"),
    ("libzvbi", "v0.2.46", "https://github.com/zapping-vbi/zvbi", "34bb6f660c5c1bacd4a66cc7b22311e4ca3c1ab5"),
)
EXCLUDED_APP_PATHS = {"AGENTS.md", "CLAUDE.md", "HANDOFF.md", "STATUS.md", "ROADMAP.md"}
EXCLUDED_APP_PREFIXES = ("docs/kyro-development/", ".dev-bridge/", "artifacts/")
FORBIDDEN_APP_SUFFIXES = (".p8", ".p12", ".cer", ".mobileprovision", ".keychain", ".keychain-db", ".ipa", ".xcarchive")
UNREVIEWED_RADIO_ARTWORK = {"musicchoice-logo-white.png", "radiobrowser-logo.png"}


def forbidden_app_member(name):
    parts = Path(name).parts
    return (any(p.lower() in {"local.xcconfig", "_codesignature"} or p.lower().startswith(".env") for p in parts)
            or name.lower().endswith(FORBIDDEN_APP_SUFFIXES))


def engine_patch_environment(engine):
    # Archives staged below the private repo must not inherit its Git prefix:
    # git apply may silently skip every path outside that prefix.
    env = {key: value for key, value in os.environ.items() if not key.startswith("GIT_")}
    env["GIT_CEILING_DIRECTORIES"] = str(engine.parent.resolve())
    return env


def is_patched_engine(engine, patches):
    if not all((engine / filename).is_file() for filename in KYRO_ENGINE_PATCH_FILES):
        return False
    env = engine_patch_environment(engine)
    # The patches overlap. Check the last in full and the first's added
    # source independently (untouched by the second patch).
    checks = ([str(patches[-1])], [
        "--include=" + KYRO_ENGINE_PATCH_FILES[0], str(patches[0]),
    ])
    return all(subprocess.run(["git", "apply", "--reverse", "--check", *args],
                              cwd=engine, env=env, capture_output=True).returncode == 0
               for args in checks)


def apply_engine_patches(engine, patches):
    env = engine_patch_environment(engine)
    for patch_path in patches:
        for mode in (["--check"], []):
            subprocess.run(["git", "apply", *mode, str(patch_path)], cwd=engine, env=env, check=True)
    if not is_patched_engine(engine, patches):
        raise ValueError("Extracted AetherEngine does not contain both Kyro patches")


def verify_ffmpeg_recipe(ffmpeg_dir):
    record = (ffmpeg_dir / "BUILD-INFO.txt").read_text()
    for name, version, _, revision in KYRO_MEDIA_INPUTS:
        if f"{name} {version} {revision}" not in record.splitlines():
            raise ValueError(f"FFmpegBuild source record changed: {name}")
    recipe = dict(re.findall(r"^(build\.sh|patches/[\w.-]+)\s+sha256 ([0-9a-f]{64})$", record, re.MULTILINE))
    if "build.sh" not in recipe or not any(path.startswith("patches/") for path in recipe):
        raise ValueError("FFmpegBuild recipe hashes are missing")
    for relative, expected in recipe.items():
        if hashlib.sha256((ffmpeg_dir / relative).read_bytes()).hexdigest() != expected:
            raise ValueError(f"FFmpegBuild recipe differs from build record: {relative}")
    return recipe


def git(repo, *args):
    return subprocess.check_output(["git", "-C", str(repo), *args])


def source_url(repository, revision):
    parsed = urlparse(repository.removesuffix(".git"))
    if (parsed.scheme != "https" or parsed.netloc != "github.com"
            or not re.fullmatch(r"/[\w.-]+/[\w.-]+", parsed.path)
            or not re.fullmatch(r"[0-9a-f]{40}", revision)):
        raise ValueError(f"Expected a GitHub repository and immutable revision: {repository}")
    return f"https://codeload.github.com{parsed.path}/tar.gz/{revision}"


def download_source(repository, revision, destination):
    url = source_url(repository, revision)
    with tempfile.TemporaryDirectory() as scratch:
        archive = Path(scratch) / "source.tar.gz"
        with urlopen(url, timeout=120) as response, archive.open("wb") as output:
            shutil.copyfileobj(response, output)
        with archive.open("rb") as downloaded:
            digest = hashlib.file_digest(downloaded, "sha256").hexdigest()
        unpacked = Path(scratch) / "unpacked"
        with tarfile.open(archive) as source:
            source.extractall(unpacked, filter="data")
        roots = list(unpacked.iterdir())
        if len(roots) != 1 or not roots[0].is_dir():
            raise ValueError(f"Unexpected source archive layout: {url}")
        shutil.move(str(roots[0]), destination)
    return {"repository": repository, "revision": revision, "archive_sha256": digest}


def download_sources(sources):
    names = set()
    destinations = set()
    for name, repository, revision, destination in sources:
        if not re.fullmatch(r"[\w.-]+", name) or name in (".", ".."):
            raise ValueError(f"Invalid source identity: {name}")
        if name in names or destination.resolve() in destinations:
            raise ValueError(f"Duplicate source destination: {name}")
        names.add(name)
        destinations.add(destination.resolve())
        source_url(repository, revision)

    with ThreadPoolExecutor(max_workers=2) as executor:
        futures = {}
        try:
            for name, repository, revision, destination in sources:
                print(f"Archiving {name} at {revision}", flush=True)
                futures[executor.submit(download_source, repository, revision, destination)] = name
            results = {}
            for future in as_completed(futures):
                results[futures[future]] = future.result()
        except BaseException:
            for future in futures:
                future.cancel()
            raise
    return {name: results[name] for name, _, _, _ in sources}


def prepare_subtitle_sources(libass_path, source_pins, manifest):
    builder = (libass_path / "build-libraries.sh").read_text()
    if builder.splitlines().count("checkout") != 1:
        raise ValueError("SwiftLibass build-libraries.sh checkout entry changed")
    build_path = libass_path / ".source/ffmpeg-kit"
    build_path.parent.mkdir(parents=True)
    manifest["subtitle_builder"] = download_source(
        source_pins["builder"]["repository"], source_pins["builder"]["revision"], build_path)
    source_map = (build_path / "scripts/source.sh").read_text()
    source_directory = build_path / "src"
    source_directory.mkdir(exist_ok=True)
    library_sources = []
    for library in source_pins["libraries"]:
        block = re.search(r"^  " + re.escape(library["name"]) + r"\)\n(.*?)^    ;;",
                          source_map, re.MULTILINE | re.DOTALL)
        if (block is None or f'SOURCE_ID="{library["tag"]}"' not in block[1]
                or f'SOURCE_REPO_URL="{library["repository"]}"' not in block[1]):
            raise ValueError(f"Subtitle builder no longer matches source pin: {library['name']}")
        library_sources.append((library["name"], library["repository"], library["revision"],
                                source_directory / library["name"]))
    manifest["subtitle_libraries"] = download_sources(library_sources)

    # Keep the included editable source trees rather than cloning new inputs.
    (libass_path / "build-local.sh").write_text(
        "\n".join(line for line in builder.splitlines() if line != "checkout") + "\n")


def package_sources(repo, output_directory):
    revision = git(repo, "rev-parse", "HEAD").decode().strip()
    pins = json.loads(git(repo, "show", f"HEAD:{RESOLVED}"))["pins"]
    source_pins = json.loads((ROOT / "scripts/ci/swift-libass-sources.json").read_text())
    libass = next(pin for pin in pins if pin["identity"] == "swift-libass")
    if libass["state"]["revision"] != source_pins["swift_libass_revision"]:
        raise ValueError("Update swift-libass-sources.json for the resolved SwiftLibass revision before release")

    output_directory.mkdir(parents=True, exist_ok=True)
    output = output_directory / f"Silo-source-{revision}.tar.gz"
    with tempfile.TemporaryDirectory() as scratch:
        tree = Path(scratch) / f"Silo-source-{revision}"
        tree.mkdir()
        app_archive = Path(scratch) / "app.tar"
        subprocess.run(["git", "-C", str(repo), "archive", "HEAD", "-o", str(app_archive)], check=True)
        with tarfile.open(app_archive) as source:
            source.extractall(tree / "app", filter="data")
        packages = tree / "packages"
        packages.mkdir()
        manifest = {"app_revision": revision, "packages": {}, "subtitle_libraries": {}}
        manifest["packages"] = download_sources([
            (pin["identity"], pin["location"], pin["state"]["revision"], packages / pin["identity"])
            for pin in pins
        ])

        prepare_subtitle_sources(packages / "swift-libass", source_pins, manifest)
        (tree / "revisions.json").write_text(json.dumps(manifest, indent=2) + "\n")
        shutil.copyfile(ROOT / "scripts/ci/REBUILD-SOURCE.md", tree / "REBUILD.md")
        with tarfile.open(output, "w:gz", compresslevel=6) as archive:
            archive.add(tree, arcname=tree.name)
    return output


def package_kyro_subtitle_sources(output_directory):
    """Stage the subtitle rebuild inputs without archiving the private app."""
    pins = json.loads((ROOT / RESOLVED).read_text())["pins"]
    source_pins = json.loads((ROOT / "scripts/ci/swift-libass-sources.json").read_text())
    wrappers = {pin["identity"]: pin for pin in pins if pin["identity"] in {"swift-libass", "swift-ass-renderer"}}
    revision = source_pins["swift_libass_revision"]
    if set(wrappers) != {"swift-libass", "swift-ass-renderer"} or wrappers["swift-libass"]["state"]["revision"] != revision:
        raise ValueError("Subtitle wrapper pins differ from the documented rebuild inputs")
    output_directory.mkdir(parents=True, exist_ok=True)
    output = output_directory / f"Kyro-subtitle-source-{revision[:12]}.tar.gz"
    if output.exists():
        raise FileExistsError(output)
    with tempfile.TemporaryDirectory(dir=output_directory) as scratch:
        stage = Path(scratch)
        tree = stage / "Kyro-subtitle-source"
        packages = tree / "packages"
        packages.mkdir(parents=True)
        manifest = {"packages": download_sources([
            (name, pin["location"], pin["state"]["revision"], packages / name)
            for name, pin in wrappers.items()
        ])}
        prepare_subtitle_sources(packages / "swift-libass", source_pins, manifest)
        (tree / "revisions.json").write_text(json.dumps(manifest, indent=2) + "\n")
        shutil.copyfile(ROOT / "scripts/ci/REBUILD-KYRO-IOS.md", tree / "REBUILD.md")
        candidate = stage / "candidate.tar.gz"
        with tarfile.open(candidate, "x:gz", compresslevel=6) as archive:
            archive.add(tree, arcname=tree.name)
        output.hardlink_to(candidate)
    return output


def package_kyro_native_sources(output_directory):
    """Collect only immutable public native inputs, never the private app tree."""
    pins = json.loads((ROOT / RESOLVED).read_text())["pins"]
    builder = next(pin for pin in pins if pin["identity"] == "ffmpegbuild")
    if builder["state"]["revision"] != KYRO_MEDIA_BUILDER:
        raise ValueError("Update Kyro media provenance for the resolved FFmpegBuild revision")
    output_directory.mkdir(parents=True, exist_ok=True)
    output = output_directory / f"Kyro-native-media-source-{KYRO_MEDIA_BUILDER[:12]}.tar.gz"
    if output.exists():
        raise FileExistsError(output)
    with tempfile.TemporaryDirectory(dir=output_directory) as scratch:
        stage = Path(scratch)
        tree = stage / "Kyro-native-media-source"
        tree.mkdir()
        engine = tree / "AetherEngine"
        ffmpeg = tree / "FFmpegBuild"
        manifest = download_sources([
            ("AetherEngine", "https://github.com/Silo-Server/AetherEngine", KYRO_ENGINE, engine),
            ("FFmpegBuild", builder["location"], KYRO_MEDIA_BUILDER, ffmpeg),
            *((name, repo, revision, tree / "upstream" / name)
              for name, _, repo, revision in KYRO_MEDIA_INPUTS),
        ])
        recipe = verify_ffmpeg_recipe(ffmpeg)
        manifest["FFmpegBuild"]["build_record_recipe_sha256"] = recipe
        manifest["AetherEngine"]["local_patches_in_order"] = []
        patch_directory = tree / "kyro-patches"
        patch_directory.mkdir()
        for name in KYRO_ENGINE_PATCHES:
            patch_path = patch_directory / name
            shutil.copyfile(ROOT / "Packages/Patches" / name, patch_path)
            manifest["AetherEngine"]["local_patches_in_order"].append({
                "name": name, "sha256": hashlib.sha256(patch_path.read_bytes()).hexdigest(),
            })
        apply_engine_patches(engine, [patch_directory / name for name in KYRO_ENGINE_PATCHES])
        (tree / "revisions.json").write_text(json.dumps(manifest, indent=2) + "\n")
        (tree / "README.txt").write_text(
            "Native-media inputs only; not the Kyro app Corresponding Source or a relink proof.\n"
            "AetherEngine already includes both Kyro patches. FFmpegBuild includes the exact\n"
            "recorded recipe, patches, notices and configuration; upstream/ contains the four\n"
            "pinned unmodified source trees to which that recipe applies its build changes.\n"
        )
        candidate = stage / "candidate.tar.gz"
        with tarfile.open(candidate, "x:gz", compresslevel=6) as archive:
            archive.add(tree, arcname=tree.name)
        # Match the IPA packager: install complete bytes, never replace a prior artifact.
        output.hardlink_to(candidate)
    return output


def package_kyro_ios_release(repo, output_directory, version, build, cache_dir=None):
    """Archive the committed iOS app snapshot plus all SwiftPM, patched engine, FFmpeg and subtitle sources."""
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", str(version)) or not re.fullmatch(r"[1-9][0-9]*", str(build)):
        raise ValueError("Expected semantic version and positive integer build number")
    revision = git(repo, "rev-parse", "HEAD").decode().strip()
    pins = json.loads(git(repo, "show", f"HEAD:{RESOLVED}"))["pins"]
    source_pins = json.loads((ROOT / "scripts/ci/swift-libass-sources.json").read_text())
    pin_map = {pin["identity"]: pin for pin in pins}
    if ("swift-libass" not in pin_map
            or pin_map["swift-libass"]["state"]["revision"] != source_pins["swift_libass_revision"]):
        raise ValueError("Update swift-libass-sources.json for the resolved SwiftLibass revision before release")
    if ("ffmpegbuild" not in pin_map
            or pin_map["ffmpegbuild"]["state"]["revision"] != KYRO_MEDIA_BUILDER):
        raise ValueError("Update Kyro media provenance for the resolved FFmpegBuild revision")

    output_directory.mkdir(parents=True, exist_ok=True)
    stem = f"Kyro-X-iOS-v{version}-Build{build}-Source"
    output = output_directory / f"{stem}.tar.gz"
    if output.exists():
        raise FileExistsError(output)

    with tempfile.TemporaryDirectory(dir=output_directory) as scratch:
        stage = Path(scratch)
        tree = stage / stem
        app_dir = tree / "app"
        packages = tree / "packages"
        app_dir.mkdir(parents=True)
        packages.mkdir(parents=True)

        app_archive = stage / "app.tar"
        subprocess.run(["git", "-C", str(repo), "archive", "HEAD", "-o", str(app_archive)], check=True)
        with tarfile.open(app_archive) as source:
            for member in source.getmembers():
                if member.isdir():
                    continue
                if member.name in EXCLUDED_APP_PATHS or member.name.startswith(EXCLUDED_APP_PREFIXES):
                    continue
                if forbidden_app_member(member.name):
                    raise ValueError(f"Refusing prohibited member in release source archive: {member.name}")
                if Path(member.name).name.lower() in UNREVIEWED_RADIO_ARTWORK:
                    raise ValueError(f"Replace artwork without redistribution permission before release: {member.name}")
                source.extract(member, app_dir, filter="data")

        expected_patches = [
            {"name": name, "sha256": hashlib.sha256((app_dir / "Packages/Patches" / name).read_bytes()).hexdigest()}
            for name in KYRO_ENGINE_PATCHES
        ]

        package_records = {}
        upstream_records = {}
        aether_record = None
        subtitle_builder_record = None
        subtitle_library_records = None

        native_cache = (Path(cache_dir) / f"Kyro-native-media-source-{KYRO_MEDIA_BUILDER[:12]}.tar.gz"
                        if cache_dir else None)
        if native_cache and native_cache.is_file():
            cached_native = stage / "cached-native"
            with tarfile.open(native_cache) as archive:
                archive.extractall(cached_native, filter="data")
            native_root = cached_native / "Kyro-native-media-source"
            native_manifest = json.loads((native_root / "revisions.json").read_text())
            if (native_manifest.get("AetherEngine", {}).get("revision") == KYRO_ENGINE
                    and native_manifest.get("AetherEngine", {}).get("local_patches_in_order") == expected_patches
                    and native_manifest.get("FFmpegBuild", {}).get("revision") == KYRO_MEDIA_BUILDER
                    and is_patched_engine(native_root / "AetherEngine",
                                          [app_dir / "Packages/Patches" / name for name in KYRO_ENGINE_PATCHES])
                    and all(native_manifest.get(name, {}).get("revision") == rev
                            for name, _, _, rev in KYRO_MEDIA_INPUTS)):
                recipe = verify_ffmpeg_recipe(native_root / "FFmpegBuild")
                shutil.move(str(native_root / "AetherEngine"), str(packages / "AetherEngine"))
                shutil.move(str(native_root / "FFmpegBuild"), str(packages / "ffmpegbuild"))
                shutil.move(str(native_root / "upstream"), str(tree / "upstream"))
                shutil.move(str(native_root / "kyro-patches"), str(tree / "kyro-patches"))
                aether_record = native_manifest["AetherEngine"]
                package_records["ffmpegbuild"] = {
                    "repository": pin_map["ffmpegbuild"]["location"],
                    "revision": KYRO_MEDIA_BUILDER,
                    "archive_sha256": native_manifest["FFmpegBuild"]["archive_sha256"],
                    "build_record_recipe_sha256": recipe,
                }
                for name, _, _, _ in KYRO_MEDIA_INPUTS:
                    upstream_records[name] = native_manifest[name]

        if aether_record is None:
            engine = packages / "AetherEngine"
            ffmpeg = packages / "ffmpegbuild"
            downloaded_native = download_sources([
                ("AetherEngine", "https://github.com/Silo-Server/AetherEngine", KYRO_ENGINE, engine),
                ("ffmpegbuild", pin_map["ffmpegbuild"]["location"], KYRO_MEDIA_BUILDER, ffmpeg),
                *((name, repo_url, rev, tree / "upstream" / name)
                  for name, _, repo_url, rev in KYRO_MEDIA_INPUTS),
            ])
            recipe = verify_ffmpeg_recipe(ffmpeg)
            patch_directory = tree / "kyro-patches"
            patch_directory.mkdir()
            for name in KYRO_ENGINE_PATCHES:
                patch_path = patch_directory / name
                shutil.copyfile(app_dir / "Packages/Patches" / name, patch_path)
            apply_engine_patches(engine, [patch_directory / name for name in KYRO_ENGINE_PATCHES])
            aether_record = {
                **downloaded_native["AetherEngine"],
                "local_patches_in_order": expected_patches,
            }
            package_records["ffmpegbuild"] = {
                **downloaded_native["ffmpegbuild"],
                "build_record_recipe_sha256": recipe,
            }
            for name, _, _, _ in KYRO_MEDIA_INPUTS:
                upstream_records[name] = downloaded_native[name]

        subtitle_cache = (Path(cache_dir) / f"Kyro-subtitle-source-{source_pins['swift_libass_revision'][:12]}.tar.gz"
                          if cache_dir else None)
        if subtitle_cache and subtitle_cache.is_file():
            cached_sub = stage / "cached-sub"
            with tarfile.open(subtitle_cache) as archive:
                archive.extractall(cached_sub, filter="data")
            sub_root = cached_sub / "Kyro-subtitle-source"
            sub_manifest = json.loads((sub_root / "revisions.json").read_text())
            sub_pkgs = sub_manifest.get("packages", {})
            sub_libs = sub_manifest.get("subtitle_libraries", {})
            if (all(name in pin_map and sub_pkgs.get(name, {}).get("revision") == pin_map[name]["state"]["revision"]
                    for name in ("swift-libass", "swift-ass-renderer"))
                    and sub_manifest.get("subtitle_builder", {}).get("revision") == source_pins["builder"]["revision"]
                    and all(sub_libs.get(lib["name"], {}).get("revision") == lib["revision"]
                            for lib in source_pins["libraries"])
                    and (sub_root / "packages/swift-libass/build-local.sh").is_file()):
                for name in ("swift-libass", "swift-ass-renderer"):
                    shutil.move(str(sub_root / "packages" / name), str(packages / name))
                    package_records[name] = sub_pkgs[name]
                subtitle_builder_record = sub_manifest["subtitle_builder"]
                subtitle_library_records = sub_libs

        remaining = [
            (pin["identity"], pin["location"], pin["state"]["revision"], packages / pin["identity"])
            for pin in pins if pin["identity"] not in package_records
        ]
        if remaining:
            package_records.update(download_sources(remaining))

        if subtitle_library_records is None:
            sub_temp = {}
            prepare_subtitle_sources(packages / "swift-libass", source_pins, sub_temp)
            subtitle_builder_record = sub_temp["subtitle_builder"]
            subtitle_library_records = sub_temp["subtitle_libraries"]

        manifest = {
            "app_revision": revision,
            "version": str(version),
            "build": str(build),
            "release_tag": f"kyro-x-ios-v{version}-build{build}",
            "AetherEngine": aether_record,
            "packages": {pin["identity"]: package_records[pin["identity"]] for pin in pins},
            "media_upstream": upstream_records,
            "subtitle_builder": subtitle_builder_record,
            "subtitle_libraries": subtitle_library_records,
        }
        (tree / "revisions.json").write_text(json.dumps(manifest, indent=2) + "\n")
        rebuild_guide = app_dir / "scripts/ci/REBUILD-KYRO-IOS.md"
        shutil.copyfile(rebuild_guide if rebuild_guide.is_file() else ROOT / "scripts/ci/REBUILD-KYRO-IOS.md",
                        tree / "REBUILD.md")
        candidate = stage / "candidate.tar.gz"
        with tarfile.open(candidate, "x:gz", compresslevel=6) as archive:
            archive.add(tree, arcname=tree.name)
        output.hardlink_to(candidate)
    return output


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output_directory", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--kyro-native-only", action="store_true",
                      help="stage Kyro's pinned native media inputs without copying private app source")
    mode.add_argument("--kyro-subtitle-only", action="store_true",
                      help="stage the pinned subtitle rebuild materials without copying private app source")
    mode.add_argument("--kyro-ios-release", action="store_true",
                      help="package the complete matching Kyro X iOS Corresponding Source archive")
    parser.add_argument("--version", help="marketing version for --kyro-ios-release")
    parser.add_argument("--build", help="build number for --kyro-ios-release")
    parser.add_argument("--cache-dir", type=Path, help="optional directory with verified dependency tarballs")
    options = parser.parse_args()
    output_directory = options.output_directory.resolve()
    if options.kyro_native_only:
        print(package_kyro_native_sources(output_directory))
    elif options.kyro_subtitle_only:
        print(package_kyro_subtitle_sources(output_directory))
    elif options.kyro_ios_release:
        if not options.version or not options.build:
            parser.error("--kyro-ios-release requires --version and --build")
        print(package_kyro_ios_release(ROOT, output_directory, options.version, options.build,
                                       options.cache_dir.resolve() if options.cache_dir else None))
    else:
        print(package_sources(ROOT, output_directory))
