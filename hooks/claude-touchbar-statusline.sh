#!/bin/bash
# Claude Code status line command, installed by Claude Touchbar.
#
# Claude Code runs it after each reply with the session's info as JSON on
# stdin, including plan usage (rate_limits.five_hour / seven_day). It
#   1. forwards that JSON to the Claude Touchbar app, for the usage ring, and
#   2. runs the status line you had before, if any, so yours keeps working.
# Exits 0 no matter what: it must never get in the way of Claude Code.
DIR="$HOME/.claude-touchbar"
SOCKET="$DIR/claude-touchbar.sock"
INPUT=$(cat)

if [ -S "$SOCKET" ] && [ "${INPUT:0:1}" = "{" ]; then
  # In the background, so the status line never waits for the app.
  printf '{"hook_event_name":"ClaudeTouchbarStatusLine","status":%s}' "$INPUT" \
    | /usr/bin/nc -U -w 1 "$SOCKET" >/dev/null 2>&1 &
fi

if [ -s "$DIR/previous-statusline-command" ]; then
  printf '%s' "$INPUT" | /bin/sh -c "$(cat "$DIR/previous-statusline-command")"
fi
exit 0
