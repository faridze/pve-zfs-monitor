#!/usr/bin/env bash
# Smoke-test built release binaries (amd64 execute; arm64 ELF check).
set -euo pipefail

DIR="${1:-}"
EXPECTED_COMMIT="${2:-}"
EXPECTED_VERSION="${3:-}"

if [[ -z "$DIR" || ! -d "$DIR" ]]; then
  echo "Usage: $0 /path/to/bundle [git_sha] [version]" >&2
  exit 64
fi

AMD64="$DIR/pve-zfs-monitor-linux-amd64"
ARM64="$DIR/pve-zfs-monitor-linux-arm64"
for f in "$AMD64" "$ARM64"; do
  if [[ ! -f "$f" ]]; then
    echo "missing $f" >&2
    exit 1
  fi
done

if ! file "$AMD64" | grep -q 'ELF 64-bit LSB executable'; then
  echo "amd64 binary not ELF: $(file "$AMD64")" >&2
  exit 1
fi
if ! file "$ARM64" | grep -Eq 'ELF 64-bit LSB executable|ARM aarch64'; then
  echo "arm64 binary not ELF aarch64: $(file "$ARM64")" >&2
  exit 1
fi

chmod +x "$AMD64"
json="$("$AMD64" version --json)"
echo "$json" | python3 -c "
import json, sys
i = json.load(sys.stdin)
assert i.get('goos') == 'linux' and i.get('goarch') == 'amd64', i
exp_v = sys.argv[1] if len(sys.argv) > 1 and sys.argv[1] else None
exp_c = sys.argv[2] if len(sys.argv) > 2 and sys.argv[2] else None
if exp_v:
    assert i.get('version') == exp_v, (exp_v, i.get('version'))
if exp_c:
    assert i.get('commit', '').startswith(exp_c[:12]) or i.get('commit') == exp_c, i
print('amd64 version ok:', i.get('version'), i.get('commit')[:12])
" "$EXPECTED_VERSION" "$EXPECTED_COMMIT"

if ! "$AMD64" help >/dev/null 2>&1; then
  echo "help command failed" >&2
  exit 1
fi

if command -v qemu-aarch64-static >/dev/null 2>&1; then
  chmod +x "$ARM64"
  qemu-aarch64-static "$ARM64" version >/dev/null
else
  echo "note: qemu-aarch64-static not present; arm64 execute smoke skipped"
fi

MANIFEST="$DIR/manifest.json"
if [[ -f "$MANIFEST" ]]; then
  python3 - "$MANIFEST" "$DIR" <<'PY'
import hashlib, json, os, sys
manifest, bundle = sys.argv[1:3]
doc = json.load(open(manifest, encoding="utf-8"))
for art in doc.get("artifacts", []):
    path = os.path.join(bundle, art["filename"])
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    got = h.hexdigest()
    if got != art["sha256"]:
        raise SystemExit(f"manifest mismatch {art['filename']}: {got} != {art['sha256']}")
print("manifest artifact hashes ok")
PY
fi

echo "bundle smoke test passed"