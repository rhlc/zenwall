#!/usr/bin/env bash
# watchdog.sh - Anti-tampering daemon for Zenwall
# Runs as root, checks every 3s that /etc/hosts blocks are intact
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
HOSTS="/etc/hosts"
MARKER_START="# >>> ZENWALL BLOCK START <<<"
STATE_FILE="/tmp/zenwall.state"

while true; do
    sleep 3

    # Check if session is still active
    if [[ -f "$STATE_FILE" ]]; then
        state="$(cat "$STATE_FILE")"
        if [[ "$state" == "idle" ]]; then
            exit 0
        fi
    else
        exit 0
    fi

    needs_fix=false

    # Check if immutable flag is set
    if ! lsattr "$HOSTS" 2>/dev/null | grep -q 'i'; then
        needs_fix=true
    fi

    # Check if block entries are present
    if ! grep -q "$MARKER_START" "$HOSTS"; then
        needs_fix=true
    fi

    if $needs_fix; then
        "$SCRIPT_DIR/zenwall-ctl.sh" reinject
    fi
done
