#!/bin/bash
# Developer install from a local build (users should use the .pkg):
#   1. copies the app to /Applications
#   2. connects it to Claude Code (relay script, hooks, start at login)
#   3. opens it
set -euo pipefail
cd "$(dirname "$0")"

APP_SRC="build/Claude Touchbar.app"
APP_DEST="/Applications/Claude Touchbar.app"

if [ ! -d "$APP_SRC" ]; then
  echo "No build found — run 'make' first." >&2
  exit 1
fi

if [ -e "$APP_DEST" ] && [ ! -w "$APP_DEST" ]; then
  echo "$APP_DEST was installed by the .pkg and belongs to the system." >&2
  echo "Run 'make pkg && open build/Claude-Touchbar.pkg' to update it instead." >&2
  exit 1
fi
pkill -x ClaudeTouchbar 2>/dev/null && sleep 1 || true
rm -rf "$APP_DEST"
cp -R "$APP_SRC" "$APP_DEST"
"$APP_DEST/Contents/MacOS/ClaudeTouchbar" --install-hooks
open "$APP_DEST"
echo "Done. Grant Accessibility access when macOS asks, then start 'claude'."
