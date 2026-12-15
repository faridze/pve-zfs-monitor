#!/usr/bin/env bash
# Fail closed if a GitHub Release tag already exists for this lab version.
set -euo pipefail

VERSION="${1:-}"
if [[ -z "$VERSION" ]]; then
  echo "usage: $0 VERSION" >&2
  exit 64
fi

TAG="v${VERSION}"
if [[ -z "${GITHUB_TOKEN:-}" || -z "${GITHUB_REPOSITORY:-}" ]]; then
  echo "GITHUB_TOKEN and GITHUB_REPOSITORY required" >&2
  exit 2
fi

code="$(
  curl -sS -o /dev/null -w '%{http_code}' \
    -H "Authorization: Bearer ${GITHUB_TOKEN}" \
    -H "Accept: application/vnd.github+json" \
    "https://api.github.com/repos/${GITHUB_REPOSITORY}/releases/tags/${TAG}"
)"

case "$code" in
  404)
    echo "GitHub release tag ${TAG} not found (ok to publish)"
    exit 0
    ;;
  200)
    echo "GitHub release tag ${TAG} already exists" >&2
    exit 1
    ;;
  *)
    echo "unexpected HTTP ${code} checking release tag ${TAG}" >&2
    exit 2
    ;;
esac