#!/usr/bin/env python3
"""Bundle the Solar SVGs referenced by BrowseIt's Flutter and Kotlin UI.

Flutter icons are required build assets. Native-only icons are bundled when
available, but Kotlin has an in-code vector fallback for missing native glyphs,
so a transient Iconify/API outage can never prevent OrbitBrowserActivity from
starting because of an optional native icon.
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

# Slugs absent from the pinned package can reuse a compatible Solar glyph.
SOLAR_FALLBACKS: dict[str, tuple[str, ...]] = {
    "menu-2-linear": ("menu-dots-bold",),
    "speedometer-linear": ("chart-2-linear",),
    "text-search-linear": ("magnifer-linear",),
    # redo-linear is absent from the pinned Solar package. Reuse the
    # equivalent available refresh glyph and keep the expected asset filename,
    # avoiding a network-only Iconify API dependency during CI builds.
    "redo-linear": ("refresh-linear",),
}

# Offline vectors for essential symbols. Keep the requested filenames stable.
BUILTIN_SVG_FALLBACKS: dict[str, str] = {
    "square-linear": (
        '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" '
        'viewBox="0 0 24 24"><rect x="3.5" y="3.5" width="17" height="17" '
        'rx="2.2" fill="none" stroke="#000000" stroke-width="1.7" '
        'stroke-linecap="round" stroke-linejoin="round"/></svg>'
    ),
    "menu-dots-linear": (
        '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" '
        'viewBox="0 0 24 24"><circle cx="12" cy="5" r="1.7" fill="#000000"/>'
        '<circle cx="12" cy="12" r="1.7" fill="#000000"/>'
        '<circle cx="12" cy="19" r="1.7" fill="#000000"/></svg>'
    ),
    "menu-dots-vertical-bold-duotone": (
        '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" '
        'viewBox="0 0 24 24"><circle cx="12" cy="5" r="2" fill="#000000"/>'
        '<circle cx="12" cy="12" r="2" fill="#000000"/>'
        '<circle cx="12" cy="19" r="2" fill="#000000"/></svg>'
    ),
    "menu-2-linear": (
        '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" '
        'viewBox="0 0 24 24"><path d="M4 6h16M4 12h16M4 18h16" fill="none" '
        'stroke="#000000" stroke-width="1.8" stroke-linecap="round"/></svg>'
    ),
}


def read_flutter_names(source_file: Path) -> list[str]:
    source = source_file.read_text(encoding="utf-8")
    marker = "static const Map<String, String> _solar"
    if marker not in source:
        raise RuntimeError("Could not find AppSvgIcon._solar map in app_svg_icon.dart")
    block = source.split(marker, 1)[1].split("\n  };", 1)[0]
    names = list(dict.fromkeys(re.findall(r"'[^']+'\s*:\s*'([a-z0-9-]+)'", block)))
    if not names:
        raise RuntimeError("No Flutter Solar icon names were found in app_svg_icon.dart")
    return names


def read_native_names(source_file: Path) -> list[str]:
    source = source_file.read_text(encoding="utf-8")
    marker = "private val solarBySymbol = mapOf("
    if marker not in source:
        raise RuntimeError("Could not find MaterialSymbolsRounded.solarBySymbol map")
    block = source.split(marker, 1)[1].split("\n    )", 1)[0]
    names = list(dict.fromkeys(re.findall(r'\bto\s+"([a-z0-9-]+)"', block)))
    if not names:
        raise RuntimeError("No native Solar icon names were found in MaterialSymbolsRounded.kt")
    return names


def load_icon_set(tarball: Path) -> dict[str, Any]:
    with tarfile.open(tarball, "r:gz") as archive:
        try:
            member = archive.getmember("package/icons.json")
        except KeyError as error:
            raise RuntimeError("npm package does not contain package/icons.json") from error
        stream = archive.extractfile(member)
        if stream is None:
            raise RuntimeError("Could not read icons.json from the npm package")
        data = json.load(stream)
    if not isinstance(data, dict) or not isinstance(data.get("icons"), dict):
        raise RuntimeError("The downloaded package is not a valid Iconify JSON set")
    return data


def download_npm_icon_set(version: str, temp_dir: Path) -> dict[str, Any]:
    npm = shutil.which("npm")
    if not npm:
        raise RuntimeError("npm is unavailable; install Node.js before downloading Solar icons")
    command = [npm, "pack", f"@iconify-json/solar@{version}", "--pack-destination",
               str(temp_dir), "--json", "--ignore-scripts"]
    print(f"Fetching official Solar icon data from npm: @iconify-json/solar@{version}")
    result = subprocess.run(command, check=False, capture_output=True, text=True, timeout=240)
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
        matches = sorted(temp_dir.glob("iconify-json-solar-*.tgz"))
        tarball = matches[-1] if matches else None
    if tarball is None or not tarball.is_file():
        raise RuntimeError("npm pack completed but its Solar package tarball was not found")
    return load_icon_set(tarball)


def resolve_icon(icon_set: dict[str, Any], name: str) -> tuple[dict[str, Any], dict[str, Any]] | None:
    icons = icon_set.get("icons", {})
    aliases = icon_set.get("aliases", {})
    current = name
    transform: dict[str, Any] = {}
    seen: set[str] = set()
    while current not in seen:
        seen.add(current)
        icon = icons.get(current)
        if isinstance(icon, dict):
            return icon, transform
        alias = aliases.get(current)
        if not isinstance(alias, dict) or not isinstance(alias.get("parent"), str):
            return None
        for key in ("hFlip", "vFlip"):
            if alias.get(key):
                transform[key] = not transform.get(key, False)
        if alias.get("rotate"):
            transform["rotate"] = (transform.get("rotate", 0) + alias["rotate"]) % 4
        current = alias["parent"]
    return None


def _number(value: Any, fallback: float) -> float:
    try:
        return float(value)
    except (TypeError, ValueError):
        return fallback


def icon_to_svg(icon_set: dict[str, Any], name: str) -> str | None:
    resolved = resolve_icon(icon_set, name)
    if resolved is None:
        return None
    icon, transform = resolved
    default_width, default_height = icon_set.get("width", 24), icon_set.get("height", 24)
    width = _number(icon.get("width"), _number(default_width, 24))
    height = _number(icon.get("height"), _number(default_height, 24))
    left = _number(icon.get("left"), 0)
    top = _number(icon.get("top"), 0)
    body = icon.get("body")
    if not isinstance(body, str) or not body.strip():
        return None
    transforms: list[str] = []
    rotate = int(transform.get("rotate", 0)) % 4
    if rotate:
        transforms.append(f"rotate({rotate * 90:g} {left + width / 2:g} {top + height / 2:g})")
    scale_x = -1 if transform.get("hFlip") else 1
    scale_y = -1 if transform.get("vFlip") else 1
    if scale_x != 1 or scale_y != 1:
        tx = (2 * left + width) if scale_x == -1 else 0
        ty = (2 * top + height) if scale_y == -1 else 0
        transforms.append(f"translate({tx:g} {ty:g}) scale({scale_x} {scale_y})")
    if transforms:
        body = f'<g transform="{" ".join(transforms)}">{body}</g>'
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{width:g}" '
           f'height="{height:g}" viewBox="{left:g} {top:g} {width:g} {height:g}">{body}</svg>')
    try:
        if not ET.fromstring(svg).tag.endswith("svg"):
            return None
    except ET.ParseError:
        return None
    return svg


def download_api_icon(name: str) -> tuple[str | None, str | None]:
    last_error: str | None = None
    for host in API_HOSTS:
        request = Request(f"https://{host}/solar/{name}.svg", headers={
            "Accept": "image/svg+xml", "User-Agent": "BrowseIt-Android-Build/2.0 (+https://github.com)"})
        try:
            with urlopen(request, timeout=20) as response:
                svg = response.read().decode("utf-8-sig", errors="strict")
            if not ET.fromstring(svg).tag.endswith("svg"):
                raise RuntimeError("response root is not SVG")
            return svg, None
        except (HTTPError, URLError, TimeoutError, UnicodeDecodeError, ET.ParseError,
                RuntimeError, OSError) as error:
            last_error = f"{host}: {error}"
            time.sleep(0.4)
    return None, last_error or "unknown Iconify API error"


def is_valid_svg(path: Path) -> bool:
    try:
        return ET.fromstring(path.read_text(encoding="utf-8")).tag.endswith("svg")
    except (OSError, UnicodeDecodeError, ET.ParseError):
        return False


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--package-version", default=DEFAULT_PACKAGE_VERSION)
    parser.add_argument("--icon-set-json", type=Path,
                        help="Optional local IconifyJSON file for testing/offline builds.")
    args = parser.parse_args()

    project_dir = Path(__file__).resolve().parents[1]
    flutter_file = project_dir / "lib" / "widgets" / "app_svg_icon.dart"
    native_file = (project_dir / "android" / "app" / "src" / "main" / "kotlin" /
                   "com" / "looply" / "browser" / "app" / "MaterialSymbolsRounded.kt")
    output_dir = project_dir / "assets" / "icons" / "svg" / "solar"

    try:
        flutter_names = read_flutter_names(flutter_file)
        native_names = read_native_names(native_file)
    except (OSError, RuntimeError) as error:
        print(f"ERROR: Could not collect Flutter/Kotlin Solar references: {error}", file=sys.stderr)
        return 1

    # Include the Kotlin-only names in the pass, but keep them optional when
    # neither npm nor a local fallback supplies an SVG: Kotlin has its own safe
    # vector fallback and must not crash the browser on a missing asset.
    names = list(dict.fromkeys([
        *flutter_names, *native_names, *BUILTIN_SVG_FALLBACKS.keys()
    ]))
    flutter_required = set(flutter_names)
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
            except (RuntimeError, subprocess.TimeoutExpired, OSError, tarfile.TarError,
                    json.JSONDecodeError) as error:
                print(f"WARN: Official npm icon package unavailable: {error}", file=sys.stderr)

    print(f"Preparing {len(names)} Solar SVG icons "
          f"({len(flutter_names)} Flutter + {len(native_names)} native references, deduplicated)...")
    failures: list[str] = []
    for index, name in enumerate(names, start=1):
        destination = output_dir / f"{name}.svg"
        svg = icon_to_svg(icon_set, name) if icon_set else None
        if svg is not None:
            destination.write_text(svg, encoding="utf-8")
            print(f"[{index}/{len(names)}] {name} (npm package)")
            continue

        fallback_used: str | None = None
        if icon_set is not None:
            for fallback_name in SOLAR_FALLBACKS.get(name, ()):
                fallback_svg = icon_to_svg(icon_set, fallback_name)
                if fallback_svg is not None:
                    svg, fallback_used = fallback_svg, fallback_name
                    break
        if svg is not None and fallback_used is not None:
            destination.write_text(svg, encoding="utf-8")
            print(f"[{index}/{len(names)}] {name} (Solar fallback: {fallback_used})")
            continue

        builtin_svg = BUILTIN_SVG_FALLBACKS.get(name)
        if builtin_svg is not None:
            try:
                if ET.fromstring(builtin_svg).tag.endswith("svg"):
                    destination.write_text(builtin_svg, encoding="utf-8")
                    print(f"[{index}/{len(names)}] {name} (built-in vector)")
                    continue
            except ET.ParseError:
                pass

        if is_valid_svg(destination):
            print(f"[{index}/{len(names)}] {name} (cached)")
            continue

        # Only Flutter assets are a hard build requirement. OrbitBrowserActivity
        # catches missing native-only assets and renders its Kotlin vector
        # fallback, so an optional API 403 cannot stop the APK build.
        if name not in flutter_required:
            print(f"[{index}/{len(names)}] {name} (native Kotlin runtime fallback)")
            continue

        svg, error = download_api_icon(name)
        if svg is not None:
            destination.write_text(svg, encoding="utf-8")
            print(f"[{index}/{len(names)}] {name} (Iconify API fallback)")
        else:
            failures.append(f"{name}: required Flutter SVG unavailable: {error}")

    missing = [name for name in flutter_names if not is_valid_svg(output_dir / f"{name}.svg")]
    if failures or missing:
        print("Solar icon download failed:", file=sys.stderr)
        for failure in failures:
            print(f" - {failure}", file=sys.stderr)
        if missing:
            print("Missing/invalid required Flutter SVGs: " + ", ".join(missing), file=sys.stderr)
        return 1

    (output_dir / "ATTRIBUTION.txt").write_text(ATTRIBUTION, encoding="utf-8")
    print(f"Ready: {len(flutter_names)} Flutter assets verified; "
          f"{len(native_names)} native references scanned; all required SVGs bundled.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
