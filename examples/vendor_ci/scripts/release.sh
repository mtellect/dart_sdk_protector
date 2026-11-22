#!/usr/bin/env bash
set -euo pipefail

: "${PRIVATE_REGISTRY_URL:?set PRIVATE_REGISTRY_URL}"
: "${SIGNING_KEY_PATH:?set SIGNING_KEY_PATH}"
: "${SIGNING_PUBLIC_KEY_PATH:?set SIGNING_PUBLIC_KEY_PATH}"
: "${SIGNING_KEY_ID:=vendor-key-1}"

export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-$(git log -1 --format=%ct)}"

flutter pub get

dart_sdk_protector doctor

dart_sdk_protector build \
  --config protector.yaml \
  --signing-key "$SIGNING_KEY_PATH" \
  --signing-key-id "$SIGNING_KEY_ID" \
  --rename-symbols

dart_sdk_protector verify \
  --package dist \
  --strict \
  --require-signature \
  --public-key "$SIGNING_PUBLIC_KEY_PATH"

dart_sdk_protector publish \
  --config protector.yaml \
  --force \
  --server "$PRIVATE_REGISTRY_URL" \
  --require-signature \
  --public-key "$SIGNING_PUBLIC_KEY_PATH"
