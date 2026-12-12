#!/usr/bin/env bash
# Lance les tests des règles hors de Roblox avec le CLI Luau
# (https://github.com/luau-lang/luau/releases). Usage : tests/run.sh [chemin/vers/luau]
set -euo pipefail
LUAU="${1:-luau}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
for f in "$ROOT"/src/shared/*.luau; do
  # Hors de Roblox : require par chemin, et un petit remplaçant de Color3.
  sed -E 's/require\(script\.Parent\.([A-Za-z]+)\)/require(".\/\1")/' "$f" \
    | sed '1a local Color3 = (Color3 :: any) or { fromRGB = function(r, g, b) return { r, g, b } end }' \
    > "$TMP/$(basename "$f")"
done
cp "$ROOT"/tests/*.spec.luau "$TMP/"
status=0
for t in "$TMP"/*.spec.luau; do
  echo "== $(basename "$t")"
  "$LUAU" "$t" || status=1
done
rm -rf "$TMP"
exit $status
