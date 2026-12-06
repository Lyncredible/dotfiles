#!/bin/sh
# Copies an image into Herdr's folder for files-plus, named after its contents, and prints
# the name. image() only draws files there, and caches them by path.
# Usage: store-image.sh <file> <dir> <ext> [decode]
#   decode: <file> holds Base64 (fetched from another machine) and is removed.
# Exit 2: no such file; 3: too large; 1: anything else. The reason goes to stderr.
# FILES_PLUS_IMAGE_MAX (bytes, default 50 MiB) and FILES_PLUS_IMAGE_KEEP (default 40).
set -e
src=$1 dir=$2 ext=$3
max=${FILES_PLUS_IMAGE_MAX:-52428800}
keep=${FILES_PLUS_IMAGE_KEEP:-40}
# Temporary files start with a dot: the cache trim below leaves them alone.
temp="$dir/.incoming-$$"
trap 'rm -f "$temp"' EXIT
if [ ! -f "$src" ]; then
  echo 'This file is no longer available' >&2
  exit 2
fi
if [ "$4" = decode ]; then
  trap 'rm -f "$temp" "$src"' EXIT
  mkdir -p "$dir"
  # macOS's base64 skips characters it doesn't know instead of failing. Before 13 it spells -d -D.
  if LC_ALL=C grep -q '[^A-Za-z0-9+/=]' "$src" ||
    { ! base64 -d < "$src" > "$temp" 2>/dev/null && ! base64 -D < "$src" > "$temp" 2>/dev/null; }
  then
    echo 'Cannot decode the image' >&2
    exit 1
  fi
  rm -f "$src"
  src=$temp
fi
size=$(wc -c < "$src" | tr -d ' ')
if [ "$size" -gt "$max" ]; then
  echo "Image too large to preview ($size bytes)" >&2
  exit 3
fi
if command -v sha1sum >/dev/null 2>&1; then sum=$(sha1sum < "$src")
elif command -v shasum >/dev/null 2>&1; then sum=$(shasum < "$src")
else sum=$(cksum < "$src")
fi
name=$(printf %s "$sum" | tr -cd '0-9a-f' | cut -c1-40).$ext
mkdir -p "$dir"
if [ ! -e "$dir/$name" ]; then
  # Another panel may store the same picture at the same moment; mv replaces it whole.
  if [ "$src" != "$temp" ]; then cp "$src" "$temp"; fi
  mv -f "$temp" "$dir/$name"
fi
touch "$dir/$name"
# The newest stay; the rest are only a cache. Names are hashes.
# shellcheck disable=SC2012
ls -t "$dir" | tail -n +"$((keep + 1))" | while IFS= read -r old; do rm -f "$dir/$old"; done
printf %s "$name"
