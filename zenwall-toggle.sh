#!/usr/bin/env bash
# zenwall-toggle.sh - Toggle focus session on click
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
STATE_FILE="/tmp/zenwall.state"

# Mandatory block hours - clicking does nothing during these
hour=$(date +%-H)
if (( hour >= 0 && hour < 12 )); then
    notify-send "Zenwall" "Mandatory block until 12:00. Cannot be disabled." -u critical 2>/dev/null || true
    exit 0
fi

if [[ -f "$STATE_FILE" ]]; then
    state="$(cat "$STATE_FILE")"
else
    state="idle"
fi

if [[ "$state" == idle ]]; then
    sudo "$SCRIPT_DIR/zenwall-ctl.sh" start 120
else
    sudo "$SCRIPT_DIR/zenwall-ctl.sh" stop
fi
