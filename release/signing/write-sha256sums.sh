#!/usr/bin/env bash
# Write SHA256SUMS for all release binaries in a version directory.
set -euo pipefail

DIR="${1:-}"
if [[ -z "$DIR" || ! -d "$DIR" ]]; then
  echo "Usage: $0 /path/to/lab/VERSION" >&2
  exit 64
fi

OUT="$DIR/SHA256SUMS"
: >"$OUT"
shopt -s nullglob
files=("$DIR"/pve-zfs-monitor-linux-*)
if [[ ${#files[@]} -eq 0 ]]; then
  echo "no linux binaries in $DIR" >&2
  exit 1
fi
(
  cd "$DIR"
  sha256sum pve-zfs-monitor-linux-* | LC_ALL=C sort -k2 >>"$OUT"
)
chmod 644 "$OUT"
echo "wrote $OUT"