#!/usr/bin/env bash
set -euo pipefail

ACTION="${1:-check}"
PATCH="$(cd "$(dirname "$0")" && pwd)/patches/flutter-3.50-protected-sdk-build.patch"
FR="${FLUTTER_ROOT:-$(dirname "$(dirname "$(readlink -f "$(command -v flutter)")")")}"

if [[ ! -f "$PATCH" ]]; then
  echo "Patch not found: $PATCH" >&2
  exit 1
fi
if [[ ! -d "$FR" ]]; then
  echo "Flutter root not found: $FR" >&2
  exit 1
fi

case "$ACTION" in
  check)
    git -C "$FR" apply --check "$PATCH"
    echo "Patch applies cleanly to $FR"
    ;;
  apply)
    git -C "$FR" apply "$PATCH"
    echo "Applied patch to $FR"
    ;;
  revert)
    git -C "$FR" apply -R "$PATCH"
    echo "Reverted patch in $FR"
    ;;
  *)
    echo "Usage: $0 [check|apply|revert]" >&2
    exit 1
    ;;
esac
