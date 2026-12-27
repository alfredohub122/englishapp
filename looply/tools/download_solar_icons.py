#!/usr/bin/env python3
"""Validate the normalized BrowseIt SVG catalogue before an Android build.

The old downloader fetched icons by vendor-specific slugs. BrowseIt now checks
in the normalized SVG artwork, and the build only needs to verify that every
Flutter and Kotlin alias points to an existing, well-formed SVG.

The --package-version argument is kept for compatibility with the existing
GitHub Actions workflow. It is informational and does not trigger a download.
"""
from __future__ import annotations

import argparse
import json
import sys
import xml.etree.ElementTree as ET
from pathlib import Path


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--package-version", default=None)
    args = parser.parse_args()

    project = Path(__file__).resolve().parents[1]
    assets = project / "assets" / "icons" / "svg"
    registry_path = assets / "icon_registry.json"
    if not registry_path.is_file():
        print(f"ERROR: icon registry not found: {registry_path}", file=sys.stderr)
        return 1

    try:
        registry = json.loads(registry_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        print(f"ERROR: invalid icon registry: {error}", file=sys.stderr)
        return 1

    aliases = registry.get("aliases")
    native_aliases = registry.get("native_aliases")
    if not isinstance(aliases, dict) or not isinstance(native_aliases, dict):
        print("ERROR: registry must contain Flutter and native alias maps", file=sys.stderr)
        return 1

    referenced: set[Path] = set()
    missing: list[str] = []
    malformed: list[str] = []
    for owner, mapping in (("Flutter", aliases), ("Kotlin", native_aliases)):
        for name, value in mapping.items():
            if not isinstance(value, str) or not value.startswith("assets/icons/svg/"):
                missing.append(f"{owner}:{name} -> invalid asset path {value!r}")
                continue
            relative = value.removeprefix("assets/icons/svg/")
            if ".." in Path(relative).parts:
                missing.append(f"{owner}:{name} -> unsafe asset path {value}")
                continue
            path = project / value
            if not path.is_file():
                missing.append(f"{owner}:{name} -> {value}")
            else:
                referenced.add(path)

    for path in sorted(assets.rglob("*.svg")):
        try:
            root = ET.fromstring(path.read_text(encoding="utf-8"))
            if not root.tag.endswith("svg"):
                malformed.append(str(path.relative_to(project)))
        except (OSError, ET.ParseError):
            malformed.append(str(path.relative_to(project)))

    if missing or malformed:
        for entry in missing:
            print(f"::error::{entry}")
        for entry in malformed:
            print(f"::error::Malformed SVG: {entry}")
        return 1

    version = f" (source artwork package {args.package_version})" if args.package_version else ""
    print(f"Validated {len(aliases)} Flutter aliases and {len(native_aliases)} Kotlin aliases{version}.")
    print(f"Validated {len(list(assets.rglob('*.svg')))} normalized SVG files.")
    print("No vendor-specific asset directory or icon filename is required at build time.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
