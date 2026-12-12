# BrowseIt asset map

The application assets live in this directory and are registered explicitly from
`pubspec.yaml`. Keep UI icons in one shared location so Flutter and the native Android
browser resolve the same vector artwork.

## Canonical folders

| Folder | Purpose |
|---|---|
| `animations/` | Lottie animations used by Flutter screens. |
| `apps/` | Bundled HTML and SVG resources for internal pages (AI Search, Docs and Help Center). |
| `games/` | Game catalogue and cover art. |
| `icons/solar/` | Solar UI SVGs shared by Flutter `AppSvgIcon` / `SolarIcon` and Kotlin `MaterialSymbolsRounded`. |
| `icons/nexa/` | NEXA assistant-specific SVG artwork. |
| `icons/svg/search-engines/` | Local search-provider brand SVGs. |
| `icons/svg/ai-models/` | Local AI-provider/model brand SVGs. |
| `icons/favicons/` | Build-time downloaded favicons for known sites. |
| `images/` | App identity, fallback avatar and other application imagery. |
| `images/share/` | Share-provider artwork. |
| `images/ai_search/` | Legacy AI Search raster artwork retained for bundled-page compatibility. |
| `images/providers/search_engines/` | Legacy raster search-provider artwork; current interface uses local SVG brand marks. |

## Offline Solar icon assets

`AppSvgIcon` and Kotlin `MaterialSymbolsRounded` use the same paths under
`icons/solar/`. The build workflow runs `tools/download_solar_icons.py` before
compiling the APK. The script reads the actual Flutter and Kotlin icon maps,
downloads the pinned official `@iconify-json/solar` data, writes each referenced
SVG into this folder, and fails the build if any required asset is missing or
invalid. The packaged app then loads those vectors offline at runtime.

Run the generation step locally when network access is available:

```bash
python3 tools/download_solar_icons.py --package-version 1.2.13
```

Do not create a second Solar collection under `android/app/src/main/assets`;
Kotlin resolves the shared Flutter assets through Flutter's asset lookup API.
