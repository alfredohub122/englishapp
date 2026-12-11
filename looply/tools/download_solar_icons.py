#!/usr/bin/env python3
"""Bundle the Solar SVGs referenced by Flutter and native Kotlin.

Primary source: the official @iconify-json/solar npm package. This avoids
GitHub Actions runners being rate-limited/blocked by Iconify's public API
(HTTP 403). The Iconify API hosts remain a fallback for icons not present in
the pinned package.
"""

from __future__ import annotations

import argparse
import json
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Any
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

DEFAULT_PACKAGE_VERSION = "1.2.13"
API_HOSTS = ("api.iconify.design", "api.simplesvg.com", "api.unisvg.com")
ATTRIBUTION = """Solar icon set by 480 Design.
License: Creative Commons Attribution 4.0 International (CC BY 4.0).
https://creativecommons.org/licenses/by/4.0/
Source data: @iconify-json/solar, published by Iconify.
"""

# A few display names used by BrowseIt are not present in the pinned Solar
# package version. Resolve them to existing Solar glyphs locally so the APK
# build never depends on the public Iconify API being reachable. The output
# files keep the original requested names, so Dart code does not need edits.
SOLAR_FALLBACKS: dict[str, tuple[str, ...]] = {
    "menu-2-linear": ("menu-dots-bold",),
    "speedometer-linear": ("chart-2-linear",),
    "text-search-linear": ("magnifer-linear",),
}

# Deterministic, offline SVGs for essential symbols that are intentionally not
# part of the pinned Solar package. These are rendered through the same
# AppSvgIcon/SolarIcon pipeline and are recolored by Flutter's SVG colorFilter.
# In particular, tabs-counter must remain a simple square outline (not a copy
# or overlapping-windows glyph).
BUILTIN_SVG_FALLBACKS: dict[str, str] = {
    "square-linear": (
        '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" '
        'viewBox="0 0 24 24">'
        '<rect x="3.5" y="3.5" width="17" height="17" rx="2.2" '
        'fill="none" stroke="#000000" stroke-width="1.7" '
        'stroke-linecap="round" stroke-linejoin="round"/>'
        '</svg>'
    ),
    # Used only by native Kotlin's more_vert button. It must be packaged even
    # though the Flutter icon map uses menu-dots-bold for its own overflow UI.
    "menu-dots-linear": (
        '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" '
        'viewBox="0 0 24 24">'
        '<circle cx="12" cy="5" r="1.7" fill="#000000"/>'
        '<circle cx="12" cy="12" r="1.7" fill="#000000"/>'
        '<circle cx="12" cy="19" r="1.7" fill="#000000"/>'
        '</svg>'
    ),
}


def read_solar_names(source_file: Path) -> list[str]:
    source = source_file.read_text(encoding="utf-8")
    marker = "static const Map<String, String> _solar"
    if marker not in source:
        raise RuntimeError("Could not find AppSvgIcon._solar map in app_svg_icon.dart")
    solar_map = source.split(marker, 1)[1].split("\n  };", 1)[0]
    names = list(dict.fromkeys(re.findall(r"'[^']+'\s*:\s*'([a-z0-9-]+)'", solar_map)))
    if not names:
        raise RuntimeError("No Solar icon names were found in AppSvgIcon._solar")
    return names


def read_native_solar_names(source_file: Path) -> list[str]:
    """Return every Solar slug used by the native Kotlin browser bridge.

    Native-only names are not necessarily present in AppSvgIcon._solar, so
    scanning only Dart silently omits assets required while OrbitBrowserActivity
    is being created. That omission used to crash the whole native Activity.
    """
    source = source_file.read_text(encoding="utf-8")
    marker = "private val solarBySymbol = mapOf("
    if marker not in source:
        raise RuntimeError(
            "Could not find MaterialSymbolsRounded.solarBySymbol map in "
            "MaterialSymbolsRounded.kt"
        )
    native_map = source.split(marker, 1)[1].split("\n    )", 1)[0]
    names = list(dict.fromkeys(re.findall(r'\bto\s+"([a-z0-9-]+)"', native_map)))
    if not names:
        raise RuntimeError("No native Solar icon names were found in MaterialSymbolsRounded.kt")
    return names


def load_json_from_tarball(tarball: Path) -> dict[str, Any]:
    with tarfile.open(tarball, "r:gz") as archive:
        try:
            member = archive.getmember("package/icons.json")
        except KeyError as error:
            raise RuntimeError("npm package does not contain package/icons.json") from error
        extracted = archive.extractfile(member)
        if extracted is None:
            raise RuntimeError("Could not read icons.json from the npm package")
        data = json.load(extracted)
    if not isinstance(data, dict) or not isinstance(data.get("icons"), dict):
        raise RuntimeError("The downloaded package is not a valid Iconify JSON set")
    return data


def download_npm_icon_set(version: str, temp_dir: Path) -> dict[str, Any]:
    npm = shutil.which("npm")
    if not npm:
        raise RuntimeError("npm is unavailable; install Node.js before downloading Solar icons")

    package = f"@iconify-json/solar@{version}"
    command = [
        npm,
        "pack",
        package,
        "--pack-destination",
        str(temp_dir),
        "--json",
        "--ignore-scripts",
    ]
    print(f"Fetching official Solar icon data from npm: {package}")
    result = subprocess.run(
        command,
        check=False,
        capture_output=True,
        text=True,
        timeout=240,
    )
    if result.returncode != 0:
        detail = (result.stderr or result.stdout).strip()
        raise RuntimeError(f"npm pack failed ({result.returncode}): {detail[-1200:]}")

    tarball: Path | None = None
    try:
        metadata = json.loads(result.stdout)
        if isinstance(metadata, list) and metadata and metadata[0].get("filename"):
            tarball = temp_dir / metadata[0]["filename"]
    except (json.JSONDecodeError, AttributeError, TypeError):
        pass

    if tarball is None or not tarball.is_file():
        candidates = sorted(temp_dir.glob("iconify-json-solar-*.tgz"))
        if candidates:
            tarball = candidates[-1]
    if tarball is None or not tarball.is_file():
        raise RuntimeError("npm pack completed but its Solar package tarball was not found")

    return load_json_from_tarball(tarball)


def _resolve_icon(icon_set: dict[str, Any], name: str) -> tuple[dict[str, Any], dict[str, Any]] | None:
    icons = icon_set.get("icons", {})
    aliases = icon_set.get("aliases", {})
    current = name
    alias_transform: dict[str, Any] = {}
    seen: set[str] = set()

    while current not in seen:
        seen.add(current)
        direct = icons.get(current)
        if isinstance(direct, dict):
            return direct, alias_transform
        alias = aliases.get(current)
        if not isinstance(alias, dict) or not isinstance(alias.get("parent"), str):
            return None
        # Iconify aliases can add transformations to the parent icon.
        if alias.get("hFlip"):
            alias_transform["hFlip"] = not alias_transform.get("hFlip", False)
        if alias.get("vFlip"):
            alias_transform["vFlip"] = not alias_transform.get("vFlip", False)
        if alias.get("rotate"):
            alias_transform["rotate"] = (
                alias_transform.get("rotate", 0) + alias["rotate"]
            ) % 4
        current = alias["parent"]
    return None


def _number(value: Any, fallback: float) -> float:
    try:
        return float(value)
    except (TypeError, ValueError):
        return fallback


def icon_to_svg(icon_set: dict[str, Any], name: str) -> str | None:
    resolved = _resolve_icon(icon_set, name)
    if resolved is None:
        return None
    icon, alias_transform = resolved
    defaults = icon_set.get("width", 24), icon_set.get("height", 24)
    width = _number(icon.get("width"), _number(defaults[0], 24))
    height = _number(icon.get("height"), _number(defaults[1], 24))
    left = _number(icon.get("left"), 0)
    top = _number(icon.get("top"), 0)
    body = icon.get("body")
    if not isinstance(body, str) or not body.strip():
        return None

    transforms: list[str] = []
    rotate = int(alias_transform.get("rotate", 0)) % 4
    if rotate:
        transforms.append(f"rotate({rotate * 90:g} {left + width / 2:g} {top + height / 2:g})")
    scale_x = -1 if alias_transform.get("hFlip") else 1
    scale_y = -1 if alias_transform.get("vFlip") else 1
    if scale_x != 1 or scale_y != 1:
        transforms.append(
            f"translate({(2 * left + width) if scale_x == -1 else 0:g} "
            f"{(2 * top + height) if scale_y == -1 else 0:g}) scale({scale_x} {scale_y})"
        )
    if transforms:
        body = f'<g transform="{" ".join(transforms)}">{body}</g>'

    svg = (
        '<svg xmlns="http://www.w3.org/2000/svg" '
        f'width="{width:g}" height="{height:g}" '
        f'viewBox="{left:g} {top:g} {width:g} {height:g}">'
        f"{body}</svg>"
    )
    try:
        root = ET.fromstring(svg)
    except ET.ParseError:
        return None
    if not root.tag.endswith("svg"):
        return None
    return svg


def download_api_icon(name: str) -> tuple[str | None, str | None]:
    last_error: str | None = None
    for host in API_HOSTS:
        url = f"https://{host}/solar/{name}.svg"
        request = Request(
            url,
            headers={
                "Accept": "image/svg+xml",
                "User-Agent": "BrowseIt-Android-Build/2.0 (+https://github.com)",
            },
        )
        try:
            with urlopen(request, timeout=20) as response:
                content = response.read()
            svg = content.decode("utf-8-sig", errors="strict")
            root = ET.fromstring(svg)
            if not root.tag.endswith("svg"):
                raise RuntimeError("response root is not SVG")
            return svg, None
        except (HTTPError, URLError, TimeoutError, UnicodeDecodeError, ET.ParseError, RuntimeError, OSError) as error:
            last_error = f"{host}: {error}"
            time.sleep(0.4)
    return None, last_error or "unknown Iconify API error"


def is_valid_svg(path: Path) -> bool:
    try:
        root = ET.fromstring(path.read_text(encoding="utf-8"))
        return root.tag.endswith("svg")
    except (OSError, UnicodeDecodeError, ET.ParseError):
        return False


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--package-version", default=DEFAULT_PACKAGE_VERSION)
    parser.add_argument(
        "--icon-set-json",
        type=Path,
        help="Optional local IconifyJSON file for testing/offline builds.",
    )
    args = parser.parse_args()

    project_dir = Path(__file__).resolve().parents[1]
    source_file = project_dir / "lib" / "widgets" / "app_svg_icon.dart"
    output_dir = project_dir / "assets" / "icons" / "solar"

    if not source_file.is_file():
        print(f"ERROR: Solar icon map not found: {source_file}", file=sys.stderr)
        return 1

    try:
        names = read_solar_names(source_file)
    except (OSError, RuntimeError) as error:
        print(f"ERROR: {error}", file=sys.stderr)
        return 1

    output_dir.mkdir(parents=True, exist_ok=True)
    icon_set: dict[str, Any] | None = None
    if args.icon_set_json:
        try:
            icon_set = json.loads(args.icon_set_json.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as error:
            print(f"ERROR: Could not read Iconify JSON: {error}", file=sys.stderr)
            return 1
    else:
        with tempfile.TemporaryDirectory(prefix="browseit-solar-") as temp:
            try:
                icon_set = download_npm_icon_set(args.package_version, Path(temp))
            except (RuntimeError, subprocess.TimeoutExpired, OSError, tarfile.TarError, json.JSONDecodeError) as error:
                print(f"WARN: Official npm icon package unavailable: {error}", file=sys.stderr)

    failures: list[str] = []
    print(
        f"Preparing {len(names)} Solar SVG icons "
        f"({len(flutter_names)} Flutter + {len(native_names)} native references, deduplicated)..."
    )
    for index, name in enumerate(names, start=1):
        destination = output_dir / f"{name}.svg"
        svg = icon_to_svg(icon_set, name) if icon_set else None

        if svg is not None:
            destination.write_text(svg, encoding="utf-8")
            print(f"[{index}/{len(names)}] {name} (npm package)")
            continue

        # Resolve known package omissions to an existing Solar glyph. Keep the
        # requested output filename stable for AppSvgIcon/SolarIcon.
        fallback_used: str | None = None
        if icon_set is not None:
            for fallback_name in SOLAR_FALLBACKS.get(name, ()):
                fallback_svg = icon_to_svg(icon_set, fallback_name)
                if fallback_svg is not None:
                    svg = fallback_svg
                    fallback_used = fallback_name
                    break
        if svg is not None and fallback_used is not None:
            destination.write_text(svg, encoding="utf-8")
            print(f"[{index}/{len(names)}] {name} (Solar fallback: {fallback_used})")
            continue

        # Essential UI glyphs must not make release builds depend on an
        # external Iconify API. Use a small local SVG when Solar has no
        # equivalent in the pinned npm package.
        builtin_svg = BUILTIN_SVG_FALLBACKS.get(name)
        if svg is None and builtin_svg is not None:
            try:
                root = ET.fromstring(builtin_svg)
                if root.tag.endswith("svg"):
                    destination.write_text(builtin_svg, encoding="utf-8")
                    print(f"[{index}/{len(names)}] {name} (built-in outline SVG)")
                    continue
            except ET.ParseError:
                pass

        # Preserve a previously validated asset if the package/API has a brief outage.
        if is_valid_svg(destination):
            print(f"[{index}/{len(names)}] {name} (cached)")
            continue

        svg, error = download_api_icon(name)
        if svg is not None:
            destination.write_text(svg, encoding="utf-8")
            print(f"[{index}/{len(names)}] {name} (Iconify API fallback)")
        else:
            failures.append(f"{name}: not in npm Solar set and API fallback failed: {error}")

    # Verify every icon referenced by Flutter or Kotlin, not just downloaded entries.
    missing = [name for name in names if not is_valid_svg(output_dir / f"{name}.svg")]
    if failures or missing:
        print("Solar icon download failed:", file=sys.stderr)
        for failure in failures:
            print(f" - {failure}", file=sys.stderr)
        if missing:
            print("Missing/invalid SVGs: " + ", ".join(missing), file=sys.stderr)
        return 1

    (output_dir / "ATTRIBUTION.txt").write_text(ATTRIBUTION, encoding="utf-8")
    print(f"Ready: all {len(names)} Solar SVG icons bundled for offline use.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
