#!/bin/bash
# Relays a hook payload (JSON on stdin) to the Claude Touchbar app's unix
# socket. Claude Code runs it, and so does Grok, which also reads
# ~/.claude/settings.json. Exits 0 no matter what — a missing or stopped app
# should never break your session.
#
# It runs on every tool call, so it starts as few processes as it can: bash
# builtins only, plus nc. The terminal lookup is cached per parent process.
DIR="$HOME/.claude-touchbar"
SOCKET="$DIR/claude-touchbar.sock"

# Read stdin without starting `cat`.
IFS= read -r -d '' INPUT
# Drop trailing newlines and spaces, as $(cat) would.
INPUT="${INPUT%"${INPUT##*[![:space:]]}"}"

[ -S "$SOCKET" ] || exit 0

if [ "${INPUT: -1}" = "}" ]; then
  EXTRA=""
  # Which app this session runs in (Terminal, Cursor, VS Code…), so the
  # buttons type into the right place.
  [ -n "$__CFBundleIdentifier" ] && EXTRA="$EXTRA,\"touchbar_host\":\"$__CFBundleIdentifier\""
  # Grok sets GROK_HOOK_EVENT for its hooks: keep its sessions apart from Claude's.
  [ -n "$GROK_HOOK_EVENT" ] && EXTRA="$EXTRA,\"touchbar_agent\":\"grok\""

  # The terminal tab the session runs in. Hooks have no terminal of their
  # own: walk up to the first parent (Claude Code, Grok) that has one. The
  # answer can't change while that parent lives, so cache it by its pid.
  CACHE="$DIR/tty/$PPID"
  TTY=""
  if [ -f "$CACHE" ]; then
    read -r TTY < "$CACHE"
  else
    PID=$PPID
    for _ in 1 2 3 4 5; do
      read -r NEXT T < <(/bin/ps -o ppid=,tty= -p "$PID" 2>/dev/null)
      case "$T" in ""|"?"|"??") ;; *) TTY=$T; break ;; esac
      [ -z "$NEXT" ] || [ "$NEXT" -le 1 ] && break
      PID=$NEXT
    done
    [ -d "$DIR/tty" ] || mkdir -p "$DIR/tty"
    printf '%s\n' "$TTY" > "$CACHE"
  fi
  [ -n "$TTY" ] && EXTRA="$EXTRA,\"touchbar_tty\":\"/dev/$TTY\""
  INPUT="${INPUT%\}}$EXTRA}"
fi

printf '%s' "$INPUT" | /usr/bin/nc -U -w 1 "$SOCKET" 2>/dev/null
exit 0
