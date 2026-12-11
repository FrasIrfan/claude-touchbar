#!/bin/bash
# Developer install from a local build (users should use the .pkg):
#   1. copies the app to /Applications
#   2. connects it to Claude Code (relay script, hooks, start at login)
#   3. opens it
set -euo pipefail
cd "$(dirname "$0")"

APP_SRC="build/Roost.app"
APP_DEST="/Applications/Roost.app"

if [ ! -d "$APP_SRC" ]; then
  echo "No build found — run 'make' first." >&2
  exit 1
fi

if [ -e "$APP_DEST" ] && [ ! -w "$APP_DEST" ]; then
  echo "$APP_DEST was installed by the .pkg and belongs to the system." >&2
  echo "Run 'make pkg && open build/Roost.pkg' to update it instead." >&2
  exit 1
fi
pkill -x Roost 2>/dev/null && sleep 1 || true
rm -rf "$APP_DEST"
# Roost was called Claude Touchbar up to 0.1.
pkill -x ClaudeTouchbar 2>/dev/null || true
OLD_APP="/Applications/Claude Touchbar.app"
if [ -e "$OLD_APP" ]; then
  rm -rf "$OLD_APP" 2>/dev/null || echo "Remove $OLD_APP yourself (the .pkg installed it, so it needs your password)." >&2
fi
cp -R "$APP_SRC" "$APP_DEST"
"$APP_DEST/Contents/MacOS/Roost" --install-hooks
open "$APP_DEST"
echo "Done. Grant Accessibility access when macOS asks, then start 'claude'."
