#!/usr/bin/env python3
"""Protect the owner-approved iOS Live TV landing from the published Build 27."""

import argparse
from hashlib import sha256
from pathlib import Path
import tarfile


ROOT = Path(__file__).resolve().parents[2]
APP = "iosApp/iosApp/"
ARCHIVE_ROOT = "Kyro-X-iOS-v1.0.166-Build27-Source"
ARCHIVE_SHA256 = "c982c56dd77c911f9c46268aa44663929ce293ec74b2929c36434cd482586c69"
BASELINE = "b15c1040db8423bf160a08be3eabf79b7c995df5"

# Narrow source slices where one file also holds downstream browsing, artwork,
# Guide or playback code. Never silently broaden the owner-approved surface.
SCOPES = {
    "phone landing and order": ("LiveTV/Home/LiveTVCompactHome.swift", "", ""),
    "existing larger-screen landing": ("LiveTV/Home/LiveTVHomeContent.swift", "", ""),
    "landing model and symbols": ("LiveTV/Home/LiveTVHomeLayout.swift", "", ""),
    "landing root and routing": ("LiveTV/LiveTVViews.swift", "enum LiveTVNavigationBackDestination:",
                                 "/// A channel's logo, or a TV placeholder"),
    "category preferences": ("LiveTV/Guide/LiveTVCategoryBrowser.swift", "struct LiveTVCategoryPreferences:",
                             "enum LiveTVCategorySearch"),
    "category directory order": ("LiveTV/Guide/LiveTVCategoryBrowser.swift", "struct LiveTVCategoryDirectory:",
                                  "enum LiveTVCategoryChoice:"),
    "categories and browser path": ("LiveTV/Guide/LiveTVCategoryBrowser.swift", "struct LiveTVHomeRoutes:",
                                    "struct LiveTVNavigationDiagnosticsView:"),
    "shell route registration": ("LiveTV/LiveTVBrowseModel.swift", "struct LiveTVShellRoutes:",
                                 "// MARK: - Screens"),
    "Live tab destination": ("ContentView.swift", "private func destinationContent(for destination:",
                             "        case .kyroRoot(let page):"),
    "pushed Live destination": ("ContentView.swift", "        case .liveTV:\n            // Pushed Live TV",
                                "        case .libraryCollection("),
    "unified Live tab adapter": ("Kyro/Shell/KyroUnifiedNavigation.swift", "struct KyroShellTab {",
                                 "extension EnvironmentValues"),
    "Live navigation destinations": ("Kyro/LiveTVNavigation/KyroLiveTVDestination.swift", "", ""),
    "Live navigation controls": ("Kyro/LiveTVNavigation/KyroLiveTVNavigationOverlay.swift", "", ""),
}

DIGESTS = {
    "phone landing and order": "52cb8dd62fd43b19e4d8bc2feb0c2e84ce7b40bdb3cc905f219bdc8befa01a46",
    "existing larger-screen landing": "f750a03e0dea1f9f4f6cd1d7f57672b9fb9c162f3791651efcfcb08072849a74",
    "landing model and symbols": "1c1704eec5b2a8ef9bdb503f855230e34a9c835d3307b90330f8ebf9f308caf1",
    "landing root and routing": "1fd48eb9a58e41c0c36be53ac7b69c5a326ce94a063de859bb70110952cff6a3",
    "category preferences": "9cacb713fdd232d0fb4acd03f9916af644fbfc40f3cc028de6506d1074c4bda3",
    "category directory order": "111990eab8d736d8ffc6e6b7645f4249d0f54d9abc089bc23a2451ffcb88fdf9",
    "categories and browser path": "1354917d6653dba3a39fb135ee69b60de66996af4eac94dffb4e764fad719509",
    "shell route registration": "975e9bfc8d6df91de346e69d066844a93dc0c9a4170270274feba6555304f6f4",
    "Live tab destination": "df1936104739af6997d04d384197a83622a8f8747eb3c0eabe4419e3bb5de533",
    "pushed Live destination": "46621bd69467007a3b01111b0cba7549c3deda2be4188c9354c582a49cfa29fb",
    "unified Live tab adapter": "8e99bc5d1c24a33fbd59684fb2f8a33705f80040a4b442c9fe8c3340e269534c",
    "Live navigation destinations": "a365b133493408cc50c59548095e8c6875c5f45f847631347b7722d378b5f122",
    "Live navigation controls": "b2cb12f977b1cdd6de0270dd459c1ca4eb05e7be0a4c0b3f72458797c452a606",
}


def extract(data, start, end):
    if not start and not end:
        return data
    marker = start.encode()
    if data.count(marker) != 1:
        raise ValueError("opening source anchor missing or ambiguous")
    offset = data.index(marker)
    stop = data.find(end.encode(), offset + len(marker))
    if stop < 0:
        raise ValueError("closing source anchor missing or out of order")
    return data[offset:stop]


def check(read, label, expected):
    failures = []
    for name, (path, start, end) in SCOPES.items():
        try:
            actual = sha256(extract(read(path), start, end)).hexdigest()
            if actual != expected[name]:
                failures.append(f"{name}: {APP}{path}")
        except (OSError, ValueError, KeyError) as error:
            failures.append(f"{name}: {error}")
    for failure in failures:
        print(f"Changed {label} landing contract: {failure}")
    if not failures:
        print(f"{label}: {len(SCOPES)} Build 27 Live TV landing contracts match")
    return not failures


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive", type=Path, help="also verify the manifest against the published source archive")
    args = parser.parse_args()
    if set(DIGESTS) != set(SCOPES):
        parser.error("incomplete Build 27 landing manifest")
    if args.archive:
        digest = sha256()
        with args.archive.open("rb") as stream:
            for chunk in iter(lambda: stream.read(1024 * 1024), b""):
                digest.update(chunk)
        if digest.hexdigest() != ARCHIVE_SHA256:
            parser.error("archive does not match the public Build 27 checksum")
        # Traverse the verified archive once and read only the named app files.
        needed = {f"{ARCHIVE_ROOT}/app/{APP}{entry[0]}": entry[0] for entry in SCOPES.values()}
        found = {}
        with tarfile.open(args.archive, "r|gz") as archive:
            for member in archive:
                if member.name in needed and member.isfile():
                    stream = archive.extractfile(member)
                    if stream:
                        found[needed[member.name]] = stream.read()
        if not check(found.__getitem__, f"Public archive {BASELINE}", DIGESTS):
            return 1
    return 0 if check(lambda path: (ROOT / APP / path).read_bytes(), "Working tree", DIGESTS) else 1


if __name__ == "__main__":
    raise SystemExit(main())
