#!/bin/sh
# Build one font pack zip (map label glyphs as pbf) from a recipe.
#
#   sh pack.sh recipes/<id>.json <out_dir>
#
# Writes <out_dir>/<id>-<version>.zip and <out_dir>/<id>-<version>.zip.sha256.
# The zip holds <fontstack>/<start>-<end>.pbf for each source and LICENSE.txt at the top.
# kazamap uses it as a ".zip" font source, with "dir" set to the fontstack name.
#
# Needs build_pbf_glyphs 1.5.1 (cargo install build_pbf_glyphs --version 1.5.1 --locked), curl, jq and zip.
# Every source is checked against its sha256 before it is used. The zip is built with fixed timestamps,
# permissions and entry order, so the same recipe and tools give the same bytes.
set -eu

RECIPE="${1:?usage: pack.sh <recipe.json> <out_dir>}"
OUT="${2:?usage: pack.sh <recipe.json> <out_dir>}"

command -v build_pbf_glyphs > /dev/null || { echo "pack.sh: build_pbf_glyphs is not installed" >&2; exit 1; }

# Check the recipe (format in README.md). Values are read with jq and passed as arguments, never run as shell code.
# The fontstack rule is the same as kazamap's (webui/fonts/build_all.sh), so a fontstack built here can be declared there.
JQ_CHECK='
def keys_only($k): (keys - $k) == [];
def fontstack: type == "string" and test("\\A[A-Za-z0-9](?:[A-Za-z0-9 _-]{0,62}[A-Za-z0-9_-])?\\z");
def url: type == "string" and test("\\Ahttps://[A-Za-z0-9.-]+(:[0-9]+)?/[A-Za-z0-9._~%+/-]+\\z");
def sha: type == "string" and test("\\A[0-9a-f]{64}\\z");
if type == "object" and keys_only(["id", "version", "sources", "license"])
    and (.id | type == "string" and test("\\A[a-z0-9_]{1,64}\\z"))
    and (.version | type == "string" and test("\\A[A-Za-z0-9][A-Za-z0-9._-]{0,31}\\z"))
    and (.sources | type == "array" and length > 0 and all(.[];
        type == "object" and keys_only(["fontstack", "url", "sha256"])
        and (.fontstack | fontstack) and (.url | url and test("\\.(otf|ttf)\\z")) and (.sha256 | sha)))
    and ([.sources[].fontstack] | length == (unique | length))
    and (.license | type == "object" and keys_only(["id", "url", "sha256"])
        and (.id | IN("OFL-1.1", "Apache-2.0", "UFL-1.0", "MIT")) and (.url | url) and (.sha256 | sha))
then (["-name", .id + "-" + .version] | @tsv), (.sources[] | [.fontstack, .url, .sha256] | @tsv), (["-license", .license.url, .license.sha256] | @tsv)
else error("the recipe does not match the format (see README.md)") end'

FETCH_MAX=512M

sha256_of() {
    if command -v sha256sum > /dev/null; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

fetch() { # <url> <file> <sha256>
    curl -fsSL --proto '=https' --proto-redir '=https' --retry 3 --connect-timeout 20 --max-time 900 --max-filesize "$FETCH_MAX" -o "$2" -- "$1"
    got="$(sha256_of "$2")"
    [ "$got" = "$3" ] || { echo "pack.sh: sha256 mismatch for $1 (expected $3, got $got)" >&2; exit 1; }
}

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/src" "$WORK/stage"
jq -r "$JQ_CHECK" "$RECIPE" > "$WORK/list"

TAB="$(printf '\t')"
: > "$WORK/names"
i=0
while IFS="$TAB" read -r name url sha; do
    case "$name" in
        -name) PACK="$url"; continue ;;
        -license) fetch "$url" "$WORK/stage/LICENSE.txt" "$sha"; continue ;;
    esac
    i=$((i + 1))
    # build_pbf_glyphs writes each file to a directory named after it, without the extension
    fetch "$url" "$WORK/src/$i.${url##*.}" "$sha"
    printf '%s\t%s\n' "$i" "$name" >> "$WORK/names"
done < "$WORK/list"

build_pbf_glyphs "$WORK/src" "$WORK/pbf"

while IFS="$TAB" read -r i name; do
    [ -f "$WORK/pbf/$i/0-255.pbf" ] || { echo "pack.sh: build_pbf_glyphs did not write $name/0-255.pbf" >&2; exit 1; }
    mv "$WORK/pbf/$i" "$WORK/stage/$name"
done < "$WORK/names"

# Fixed timestamps, permissions and entry order make the zip reproducible
find "$WORK/stage" -type d -exec chmod 755 {} +
find "$WORK/stage" -type f -exec chmod 644 {} +
find "$WORK/stage" -exec env TZ=UTC touch -t 198001010000.00 {} +

mkdir -p "$OUT"
ZIP="$(cd "$OUT" && pwd)/$PACK.zip"
rm -f "$ZIP"
(cd "$WORK/stage" && find . -type f | sed 's|^\./||' | LC_ALL=C sort | TZ=UTC zip -X -D -q -9 "$ZIP" -@)
(cd "$OUT" && printf '%s  %s\n' "$(sha256_of "$PACK.zip")" "$PACK.zip" > "$PACK.zip.sha256")
echo "pack.sh: $OUT/$PACK.zip $(du -h "$ZIP" | cut -f1)"
cat "$OUT/$PACK.zip.sha256"
