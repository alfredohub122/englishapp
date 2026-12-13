# BrowseIt SVG assets

- `solar/`: shared interface vectors used by Flutter (`AppSvgIcon`) and Android (`MaterialSymbolsRounded`).
- `search-engines/`: local provider marks used by the search-engine picker.
- `ai-models/`: local provider/model marks used by the on-device AI model UI.

All interface glyphs are bundled as SVG assets. Flutter resolves them through `flutter_svg`; Android renders the same `solar/` files through AndroidSVG. No runtime Iconify request or rasterized interface glyph is required. The pinned Solar downloader is available at `tools/download_solar_icons.py` for refreshing the referenced set when a build environment has network access.
