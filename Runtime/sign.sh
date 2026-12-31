#!/bin/bash
set -eu
app=$1
identity=${SIGN_IDENTITY:-}
if [[ -z "$identity" && -f .build/sign-identity ]]; then
  identity=$(cat .build/sign-identity)
  [[ -n "$identity" ]] || exit 1
fi
codesign --force --sign "${identity:--}" "$app"
codesign --verify --strict "$app"
