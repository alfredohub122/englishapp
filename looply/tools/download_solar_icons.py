#!/usr/bin/env python3
"""Download every Solar SVG referenced by AppSvgIcon into Flutter assets."""

from __future__ import annotations

import re
import sys
import time
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen


def main() -> int:
    project_dir = Path(__file__).resolve().parents[1]
    source_file = project_dir / "lib" / "widgets" / "app_svg_icon.dart"
    output_dir = project_dir / "assets" / "icons" / "solar"

    if not source_file.is_file():
        print(f"ERROR: Solar icon map not found: {source_file}", file=sys.stderr)
        return 1

    source = source_file.read_text(encoding="utf-8")
    marker = "static const Map<String, String> _solar"
    if marker not in source:
        print("ERROR: Could not find AppSvgIcon._solar map.", file=sys.stderr)
        return 1

    solar_map = source.split(marker, 1)[1].split("\n  };", 1)[0]
    names = list(dict.fromkeys(re.findall(r"'[^']+'\s*:\s*'([a-z0-9-]+)'", solar_map)))
    if not names:
        print("ERROR: No Solar icon names were found in AppSvgIcon._solar.", file=sys.stderr)
        return 1

    output_dir.mkdir(parents=True, exist_ok=True)
    print(f"Downloading {len(names)} Solar SVG icons from Iconify...")

    failures: list[str] = []
    api_hosts = ("api.iconify.design", "api.simplesvg.com", "api.unisvg.com")
    for index, name in enumerate(names, start=1):
        destination = output_dir / f"{name}.svg"
        downloaded = False
        last_error: Exception | None = None

        # Iconify publishes backup API hosts; try them in order if the primary
        # endpoint is unavailable in the GitHub Actions runner.
        for host_index, host in enumerate(api_hosts):
            url = f"https://{host}/solar/{name}.svg"
            request = Request(
                url,
                headers={
                    "Accept": "image/svg+xml",
                    "User-Agent": "BrowseIt-Android-Build/1.0 (+https://github.com)",
                },
            )
            try:
                with urlopen(request, timeout=15) as response:
                    if response.status != 200:
                        raise RuntimeError(f"HTTP {response.status}")
                    content = response.read()
                decoded = content.decode("utf-8-sig", errors="strict")
                if "<svg" not in decoded[:1000] or "</svg>" not in decoded:
                    raise RuntimeError("Iconify response is not a complete SVG document")
                destination.write_text(decoded, encoding="utf-8")
                downloaded = True
                print(f"[{index}/{len(names)}] {name} ({host})")
                break
            except (HTTPError, URLError, TimeoutError, UnicodeDecodeError, RuntimeError, OSError) as error:
                last_error = error
                if host_index < len(api_hosts) - 1:
                    time.sleep(1)

        if not downloaded:
            # A previously downloaded valid copy may be reused during a brief
            # Iconify outage; otherwise fail the build rather than ship blanks.
            try:
                existing = destination.read_text(encoding="utf-8")
                if "<svg" in existing[:1000] and "</svg>" in existing:
                    print(f"[{index}/{len(names)}] {name} (cached)")
                    continue
            except OSError:
                pass
            failures.append(f"{name}: {last_error or 'unknown download error'}")

    if failures:
        print("Iconify download failures:", file=sys.stderr)
        for failure in failures:
            print(f" - {failure}", file=sys.stderr)
        return 1

    missing_or_invalid = []
    for name in names:
        path = output_dir / f"{name}.svg"
        try:
            svg = path.read_text(encoding="utf-8")
            if "<svg" not in svg[:1000] or "</svg>" not in svg:
                missing_or_invalid.append(name)
        except OSError:
            missing_or_invalid.append(name)

    if missing_or_invalid:
        print("ERROR: Missing or invalid Solar SVGs: " + ", ".join(missing_or_invalid), file=sys.stderr)
        return 1

    print(f"Ready: {len(names)} Solar SVG icons bundled for offline use.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
