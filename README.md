# kazamap-fonts

Font packs for [kazamap](https://kazamap.com) map labels.

Each pack is a zip of glyph ranges as pbf (`<fontstack>/<start>-<end>.pbf`), the format MapLibre loads, with the font's license as `LICENSE.txt`. The zips are published as [releases](https://github.com/kazamap-hq/kazamap-fonts/releases), one per font and version (tag `<id>-<version>`). A release is never replaced once published.

## Using a pack in kazamap

Declare the zip as a `.zip` font source (`data/fonts.json` in a region pack). Set `dir` to the fontstack name:

```json
{
    "sources": [
        {
            "fontstack": "Noto Sans CJK JP Regular",
            "url": "https://github.com/kazamap-hq/kazamap-fonts/releases/download/noto_sans_cjk_jp-Sans2.004/noto_sans_cjk_jp-Sans2.004.zip",
            "sha256": "<sha256 from the release>",
            "dir": "Noto Sans CJK JP Regular"
        }
    ],
    "license": { "id": "OFL-1.1", "url": "...", "sha256": "..." }
}
```

## Recipes

`recipes/<id>.json` says where the original font files come from:

- `id`: lowercase letters, digits and `_`
- `version`: the font's own version (for Noto CJK, the tag such as `Sans2.004`)
- `sources`: one OTF or TTF file per fontstack, each with `fontstack`, `url` (https) and `sha256`
- `license`: `id` (`OFL-1.1`, `Apache-2.0`, `UFL-1.0` or `MIT`), `url` and `sha256` of the license text

## Building a pack yourself

You need [build_pbf_glyphs](https://crates.io/crates/build_pbf_glyphs) 1.5.1, curl, jq and zip.

```sh
cargo install build_pbf_glyphs --version 1.5.1 --locked
sh pack.sh recipes/noto_sans_cjk_jp.json out
```

This writes `out/<id>-<version>.zip` and its `.sha256`. Every source is checked against its sha256 first. The zip has fixed timestamps and entry order, so the same recipe and tools give the same bytes.

The release workflow (`.github/workflows/release.yml`) runs the same script. It is started by hand with the recipe name.

## License

The scripts in this repository are under the Apache License 2.0 (`LICENSE`). Each font keeps its own license, which is included in its zip.
