#!/usr/bin/env bash
# Finish what `flutter build web --web-content-hash` starts. That flag puts a
# content hash in the names of main.dart.js and assets/*, but not of the files
# that lead to them, so a cache could still serve the previous release:
# Cloudflare lets browsers keep .js files for hours, whatever nginx asks for.
# Renames flutter_bootstrap.js, splash/splash.js and canvaskit/ the same way.
# Only index.html, which is never cached, keeps its name as the way in.
#
# Usage: fingerprint-web.sh <copy of build/web>
set -Eeuo pipefail

die() { echo "[fingerprint-web] ERROR: $*" >&2; exit 1; }

cd "${1:?usage: fingerprint-web.sh <copy of build/web>}"

short_hash() { sha256sum | cut -c1-8; }

# replace_ref <file> <old text> <new text>: the old text must occur exactly once.
replace_ref() {
  local content rest
  content="$(cat "$1")"
  rest="${content#*"$2"}"
  [ "$rest" != "$content" ] || die "'$2' not found in $1"
  [ "${rest#*"$2"}" = "$rest" ] || die "'$2' occurs more than once in $1"
  printf '%s\n' "${content%%"$2"*}$3$rest" > "$1"
}

for file in index.html flutter_bootstrap.js splash/splash.js canvaskit/canvaskit.js; do
  [ -f "$file" ] || die "$file is missing"
done
main_js="$(sed -n 's/.*"mainJsPath":"\(main\.dart\.[0-9a-f]\{8\}\.js\)".*/\1/p' flutter_bootstrap.js)"
[ -n "$main_js" ] && [ -f "$main_js" ] || die "no hashed main.dart.js; build with --web-content-hash"

# canvaskit.js and canvaskit.wasm must come from the same Flutter version.
canvaskit="canvaskit.$(find canvaskit -type f -print0 | LC_ALL=C sort -z | xargs -0 cat | short_hash)"
mv canvaskit "$canvaskit"
replace_ref flutter_bootstrap.js '_flutter.loader.load({' \
  "_flutter.loader.load({
  config: { canvasKitBaseUrl: \"$canvaskit/\" },"

# The bootstrap comes last: its hash covers the names written into it above.
for file in splash/splash.js flutter_bootstrap.js; do
  hashed="${file%.js}.$(short_hash < "$file").js"
  mv "$file" "$hashed"
  replace_ref index.html "src=\"$file\"" "src=\"$hashed\""
done

# Lists the names from before this script; nothing reads it.
rm -f precache_manifest.json

echo "[fingerprint-web] index.html -> $hashed -> $main_js, $canvaskit/"
