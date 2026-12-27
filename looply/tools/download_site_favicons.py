#!/usr/bin/env python3
"""Fetch PNG favicons for BrowseIt's curated, first-party-known site list."""
from __future__ import annotations
import re
import sys
import time
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen
from urllib.parse import urlparse


def main() -> int:
    project = Path(__file__).resolve().parents[1]
    models = project / "lib" / "core" / "models" / "parts" / "browser_state.dart"
    out = project / "assets" / "icons" / "favicons"
    text = models.read_text(encoding="utf-8")
    # Intentionally parse only the hard-coded curated allSites list; no user URLs.
    section = text.split("const List<QuickSite> allSites", 1)[1].split("\n];", 1)[0]
    urls = re.findall(r"QuickSite\(name:\s*'[^']+'\s*,\s*url:\s*'([^']+)'", section)
    hosts = sorted({re.sub(r"^www\.", "", urlparse(url).hostname or "") for url in urls})
    if not hosts:
        print("ERROR: no known sites were found in browser_state.dart", file=sys.stderr)
        return 1
    out.mkdir(parents=True, exist_ok=True)
    failures: list[str] = []
    for index, host in enumerate(hosts, 1):
        name = re.sub(r"[^a-z0-9.-]", "_", host.lower()) + ".png"
        path = out / name
        if path.exists() and path.stat().st_size > 256:
            print(f"[{index}/{len(hosts)}] {host} (cached)")
            continue
        candidates = [
            f"https://t3.gstatic.com/faviconV2?client=SOCIAL&type=FAVICON&fallback_opts=TYPE,SIZE,URL&url=https://{host}&size=128",
            f"https://www.google.com/s2/favicons?domain={host}&sz=128",
        ]
        saved = False
        last_error = "no response"
        for url in candidates:
            try:
                req = Request(url, headers={"User-Agent": "BrowseIt-Android-Build/1.0", "Accept": "image/png,image/*"})
                with urlopen(req, timeout=18) as response:
                    data = response.read()
                    content_type = response.headers.get("Content-Type", "")
                if len(data) < 256 or not data.startswith(b"\x89PNG\r\n\x1a\n"):
                    raise ValueError(f"not a PNG ({content_type})")
                path.write_bytes(data)
                saved = True
                print(f"[{index}/{len(hosts)}] {host}")
                break
            except (HTTPError, URLError, TimeoutError, OSError, ValueError) as error:
                last_error = str(error)
                time.sleep(.35)
        if not saved:
            failures.append(f"{host}: {last_error}")
            print(f"::warning::Favicon not downloaded for {host}: {last_error}")
    # Favicons are enhancements; a provider outage must not block an APK build.
    if failures:
        print(f"Completed with {len(failures)} favicon fallback(s); network fallback remains enabled.")
    print(f"Prepared {len(list(out.glob('*.png')))} favicons in {out}")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
