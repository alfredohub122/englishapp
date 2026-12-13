# SVG icon assets

The shared `solar/` interface glyphs are from the Solar icon set by 480 Design,
licensed under Creative Commons Attribution 4.0 International (CC BY 4.0).

- License: https://creativecommons.org/licenses/by/4.0/
- Published source package: `@iconify-json/solar@1.2.13`
- The `search-engines/` and `ai-models/` directories contain provider marks and
  are trademarks/assets of their respective owners; they are not part of the
  Solar icon set.

The project renders these files as SVG in Flutter (`flutter_svg`) and Android
(AndroidSVG). The Flutter asset manifest is still used to package the resource
files into the application bundle; no separate YAML-based icon registry or
runtime icon service is used.
