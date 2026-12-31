#!/bin/bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
mount=$(mktemp -d)
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$mount" "$1"
trap 'hdiutil detach "$mount" && rmdir "$mount"' EXIT
test "$(readlink "$mount/Applications")" = /Applications
test -s "$mount/.DS_Store"
test -s "$mount/.background.tiff"
bash "$here/../verify-release.sh" "$mount/Cricket.app" "$2" "$3"
