#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PATCH="$SCRIPT_DIR/patches/flutter-3.50-protected-sdk-build.patch"
BRANCH="expose-frontend-server-starter-path"
WORK_DIR="${FLUTTER_UPSTREAM_DIR:-$PWD/flutter}"
REPO_URL=""
EXISTING=""
REF=""
RUN_TEST=1
DO_COMMIT=0
DO_PUSH=0
DO_PR=0

usage() {
  cat <<'EOF'
Usage: upstream_flutter_patch.sh [options]

Clones a Flutter fork, applies the protected-SDK build option patch, and runs
the Flutter tools option-bundle test.

Options:
  --dir PATH          Clone/worktree directory (default: ./flutter)
  --existing PATH     Use an existing Flutter git checkout via git worktree
  --repo-url URL      Clone this repository instead of forking via gh
  --ref REF           Base ref (default: upstream/master; HEAD with --existing)
  --no-test           Skip the Flutter tools test
  --commit            Commit the changes on the new branch
  --push              Push the branch to origin
  --pr                Create a PR with gh (implies --push)
  --help              Show this help

Environment:
  FLUTTER_UPSTREAM_DIR   Alternative default clone directory
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dir)
      WORK_DIR="${2:?--dir requires a path}"
      shift 2
      ;;
    --existing)
      EXISTING="${2:?--existing requires a Flutter checkout path}"
      shift 2
      ;;
    --repo-url)
      REPO_URL="${2:?--repo-url requires a URL}"
      shift 2
      ;;
    --ref)
      REF="${2:?--ref requires a git ref}"
      shift 2
      ;;
    --no-test)
      RUN_TEST=0
      shift
      ;;
    --commit)
      DO_COMMIT=1
      shift
      ;;
    --push)
      DO_PUSH=1
      shift
      ;;
    --pr)
      DO_PR=1
      DO_PUSH=1
      shift
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ ! -f "$PATCH" ]]; then
  echo "Patch not found: $PATCH" >&2
  exit 1
fi
if [[ "$DO_PUSH" -eq 1 && "$DO_COMMIT" -eq 0 ]]; then
  echo "--push and --pr require --commit." >&2
  exit 1
fi
if [[ -n "$EXISTING" && "$DO_PUSH" -eq 1 ]]; then
  echo "Use --repo-url <your-fork> when pushing from an existing checkout." >&2
  exit 1
fi
if [[ -e "$WORK_DIR" && -n "$(ls -A "$WORK_DIR" 2>/dev/null || true)" ]]; then
  echo "Target directory already exists and is not empty: $WORK_DIR" >&2
  echo "Choose another path with --dir or remove it." >&2
  exit 1
fi

mkdir -p "$(dirname "$WORK_DIR")"
WORK_PARENT="$(cd "$(dirname "$WORK_DIR")" && pwd)"
WORK_DIR="$WORK_PARENT/$(basename "$WORK_DIR")"

if [[ -n "$EXISTING" ]]; then
  if ! git -C "$EXISTING" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "Not a git checkout: $EXISTING" >&2
    exit 1
  fi
  BASE_REF="${REF:-HEAD}"
  echo "Creating worktree from $EXISTING at $BASE_REF -> $WORK_DIR"
  git -C "$EXISTING" worktree add -b "$BRANCH" "$WORK_DIR" "$BASE_REF"
elif [[ -n "$REPO_URL" ]]; then
  echo "Cloning $REPO_URL -> $WORK_DIR"
  git clone "$REPO_URL" "$WORK_DIR"
elif command -v gh >/dev/null 2>&1; then
  if ! gh auth status >/dev/null 2>&1; then
    echo "gh is installed but not authenticated. Run: gh auth login" >&2
    exit 1
  fi
  echo "Creating/finding GitHub fork of flutter/flutter..."
  gh repo fork flutter/flutter --clone=false >/dev/null 2>&1 || true
  LOGIN="$(gh api user --jq .login)"
  git clone "https://github.com/$LOGIN/flutter.git" "$WORK_DIR"
  git -C "$WORK_DIR" remote add upstream https://github.com/flutter/flutter.git
else
  echo "gh is not installed; cloning upstream flutter/flutter."
  echo "You will need to fork and push manually before opening a PR."
  git clone https://github.com/flutter/flutter.git "$WORK_DIR"
fi

cd "$WORK_DIR"
if [[ -z "$EXISTING" ]]; then
  if ! git remote get-url upstream >/dev/null 2>&1; then
    git remote add upstream https://github.com/flutter/flutter.git
  fi
  git fetch upstream --tags
  git checkout -B "$BRANCH" "${REF:-upstream/master}"
fi

echo "Applying patch..."
git apply --check "$PATCH"
git apply "$PATCH"

if [[ "$RUN_TEST" -eq 1 ]]; then
  echo "Bootstrapping Flutter tool..."
  ./bin/flutter --version
  echo "Running Flutter tools option-bundle test..."
  (
    cd packages/flutter_tools
    ../../bin/cache/dart-sdk/bin/dart test \
      test/general.shard/runner/options/build_info_options_bundle_test.dart
  )
fi

if [[ "$DO_COMMIT" -eq 1 ]]; then
  git add \
    packages/flutter_tools/lib/src/runner/options/common_options.dart \
    packages/flutter_tools/test/general.shard/runner/options/build_info_options_bundle_test.dart
  git commit -m "[flutter_tools] expose frontend-server-starter-path on build commands"
fi

if [[ "$DO_PUSH" -eq 1 ]]; then
  git push -u origin HEAD
fi

if [[ "$DO_PR" -eq 1 ]]; then
  if ! command -v gh >/dev/null 2>&1; then
    echo "Cannot create PR: gh is not installed." >&2
    exit 1
  fi
  gh pr create --repo flutter/flutter --base master \
    --title "[flutter_tools] expose frontend-server-starter-path on build commands" \
    --body "This registers the existing frontendServerStarterPath option on Android, Apple, and desktop build option bundles. BuildInfo already propagates the value to Gradle, Xcode, and the build system; this exposes it on normal flutter build commands. Includes a unit test for the option bundles."
fi

cat <<EOF

Done.
  Repository: $WORK_DIR
  Branch:     $BRANCH
  Patch:      $PATCH

Next:
  cd "$WORK_DIR"
  git status
  # Add tests/review changes, then push/open a PR if not already done.
EOF
