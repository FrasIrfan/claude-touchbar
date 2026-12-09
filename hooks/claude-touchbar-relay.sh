#!/bin/bash
# Relays a Claude Code hook payload (JSON on stdin) to the Claude Touchbar
# app's unix socket. Exits 0 no matter what — a missing or stopped app
# should never break your Claude Code session.
SOCKET="$HOME/.claude-touchbar/claude-touchbar.sock"

if [ -S "$SOCKET" ]; then
  INPUT=$(cat)
  # Tell the app which app this Claude session runs in (Terminal, Cursor,
  # VS Code…) so its buttons type into the right place.
  if [ -n "$__CFBundleIdentifier" ] && [ "${INPUT: -1}" = "}" ]; then
    INPUT="${INPUT%\}},\"touchbar_host\":\"$__CFBundleIdentifier\"}"
  fi
  printf '%s' "$INPUT" | /usr/bin/nc -U -w 1 "$SOCKET" 2>/dev/null
else
  cat > /dev/null
fi

exit 0
