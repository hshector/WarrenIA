#!/usr/bin/env bash
# Builds the public mirror of this repo in OUT_DIR (same kit in every repo):
#   1. tracked files at HEAD, minus the paths/globs in .public/exclude.txt
#   2. <!-- private:start --> … <!-- private:end --> blocks (own lines) removed from *.md
#   3. replacements from .public/replace.txt (GLOB<TAB>PERL_REGEX<TAB>TEXT; {{OWNER}} = public owner)
#   4. .public/overlay/ copied on top (public README, SECURITY…)
#   5. image metadata (EXIF/GPS…) stripped
#   6. GUARD: exits non-zero, publishing nothing, if any .public/denylist.txt term is left
#
#   PUBLIC_REPO=owner/name .public/export.sh OUT_DIR
set -euo pipefail
shopt -s nullglob dotglob

ROOT=$(git rev-parse --show-toplevel)
OUT=${1:?usage: .public/export.sh OUT_DIR}
case "$OUT" in "" | "/" | "$ROOT" | "$ROOT"/*) echo "refusing to export into '$OUT'" >&2; exit 2 ;; esac
OWNER=${PUBLIC_REPO%%/*}
OWNER=${OWNER:-OWNER}

rm -rf "$OUT"
mkdir -p "$OUT"
git -C "$ROOT" archive --format=tar HEAD | tar -x -C "$OUT"

# 1. Excluded paths (globs allowed).
while IFS= read -r p || [ -n "$p" ]; do
  case "$p" in "" | \#*) continue ;; *..*) echo "bad exclude path: $p" >&2; exit 2 ;; esac
  for f in "$OUT"/$p; do rm -rf -- "$f"; done
done < "$ROOT/.public/exclude.txt"

# 2. Private blocks in Markdown (markers on their own line; inline mentions are left alone).
find "$OUT" -type f -name '*.md' -print0 |
  xargs -0 -r perl -0pi -e 's/^[ \t]*<!-- private:start -->[ \t]*\n.*?^[ \t]*<!-- private:end -->[ \t]*\n(?:[ \t]*\n)?//gms'
if grep -rlE --include='*.md' '^[[:space:]]*<!-- private:(start|end) -->[[:space:]]*$' "$OUT"; then
  echo "unbalanced private block in the files above" >&2; exit 1
fi

# 3. Replacements, in file order.
if [ -f "$ROOT/.public/replace.txt" ]; then
  while IFS=$'\t' read -r glob from to || [ -n "$glob" ]; do
    case "$glob" in "" | \#*) continue ;; esac
    to=${to//\{\{OWNER\}\}/$OWNER}
    find "$OUT" -type f -path "$OUT/$glob" -print0 |
      xargs -0 -r grep -lIZP -- "$from" |
      xargs -0 -r env FROM="$from" TO="$to" perl -pi -e 's/$ENV{FROM}/$ENV{TO}/g'
  done < "$ROOT/.public/replace.txt"
fi

# 4. Public-facing files.
if [ -d "$ROOT/.public/overlay" ]; then cp -R "$ROOT/.public/overlay/." "$OUT/"; fi

# 5. Image metadata (EXIF/GPS, camera, editing software…).
if command -v exiftool >/dev/null; then
  exiftool -q -q -r -all= -overwrite_original \
    -ext jpg -ext jpeg -ext png -ext webp -ext heic -ext gif -ext tif -ext tiff "$OUT" || true
  left=$(exiftool -q -q -r -if '$GPSLatitude or $GPSPosition or $SerialNumber' -p '$Directory/$FileName' \
    -ext jpg -ext jpeg -ext png -ext webp -ext heic "$OUT" || true)
  if [ -n "$left" ]; then echo "metadata left in:"$'\n'"$left" >&2; exit 1; fi
elif [ -n "${CI:-}" ]; then
  echo "exiftool is required in CI" >&2; exit 1
else
  echo "warning: exiftool not installed, image metadata NOT stripped" >&2
fi

# 6. Denylist: file names and text contents.
patterns=$(mktemp)
trap 'rm -f "$patterns"' EXIT
grep -vE '^[[:space:]]*(#|$)' "$ROOT/.public/denylist.txt" > "$patterns"
bad=0
if (cd "$OUT" && find . -print | grep -iEf "$patterns"); then
  echo "^ file names with denied terms" >&2; bad=1
fi
if grep -rInoiEf "$patterns" "$OUT" | sed "s|^$OUT/||"; then
  echo "^ denied terms (file:line:match)" >&2; bad=1
fi
[ "$bad" -eq 0 ] || { echo "public export blocked: nothing was published" >&2; exit 1; }

echo "public export OK: $(find "$OUT" -type f | wc -l | tr -d ' ') files in $OUT"
