#!/bin/sh
# Puts a content hash in the address of every script, stylesheet and image, so a
# cache can never serve the previous release: Cloudflare lets browsers keep .js
# files for hours, whatever nginx asks for. The hash goes in the name of the
# folder, assets.<hash>/, so the modules keep finding each other by the names
# they have in the source. index.html is never cached and leads to the new name.
#
# Usage: fingerprint.sh <folder with index.html and assets/>
set -eu

die() { echo "[fingerprint] ERROR: $*" >&2; exit 1; }

cd "${1:?usage: fingerprint.sh <folder with index.html and assets/>}"
[ -f index.html ] || die "index.html is missing"
[ -d assets ] || die "assets/ is missing"

# Everything index.html points to must exist, and must be in assets/.
refs="$(grep -oE '(src|href)="[^"]*"' index.html | sed 's/^[a-z]*="//; s/"$//')"
for ref in $refs; do
  case "$ref" in assets/*) ;; *) die "index.html uses '$ref', which gets no hash" ;; esac
  [ -s "$ref" ] || die "index.html uses '$ref', which is missing"
done
for kind in js css; do
  echo "$refs" | grep -q "\.$kind\$" || die "index.html loads no .$kind file"
done

# So must everything a script names with a relative path.
find assets -type f -name '*.js' | while IFS= read -r file; do
  grep -oE "'\.\.?/[^']*'" "$file" | tr -d "'" | while IFS= read -r ref; do
    [ -s "$(dirname "$file")/$ref" ] || die "$file uses '$ref', which is missing"
  done
done

hash="$(find assets -type f | LC_ALL=C sort | xargs sha256sum | sha256sum | cut -c1-12)"
[ "${#hash}" -eq 12 ] || die "could not compute the hash"
mv assets "assets.$hash"
sed -i "s#=\"assets/#=\"assets.$hash/#g" index.html
if grep -q '"assets/' index.html; then die "index.html still uses a name without a hash"; fi

echo "[fingerprint] index.html -> assets.$hash/"
