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

invalidate_tool_snapshot() {
  rm -f "$FR/bin/cache/flutter_tools.snapshot" "$FR/bin/cache/flutter_tools.stamp"
}

rebuild_tool() {
  invalidate_tool_snapshot
  "$FR/bin/flutter" --version >/dev/null
}

case "$ACTION" in
  check)
    git -C "$FR" apply --check "$PATCH"
    echo "Patch applies cleanly to $FR"
    ;;
  apply)
    git -C "$FR" apply "$PATCH"
    rebuild_tool
    echo "Applied patch to $FR and rebuilt the Flutter tool snapshot"
    ;;
  revert)
    git -C "$FR" apply -R "$PATCH"
    rebuild_tool
    echo "Reverted patch in $FR and rebuilt the Flutter tool snapshot"
    ;;
  *)
    echo "Usage: $0 [check|apply|revert]" >&2
    exit 1
    ;;
esac
