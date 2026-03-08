#!/usr/bin/env bash
# zenwall-ctl.sh - Privileged control script for Zenwall
# Run via sudo: manages /etc/hosts blocking and watchdog lifecycle
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BLOCKLIST="$SCRIPT_DIR/blocklist.txt"
STATE_FILE="/tmp/zenwall.state"
WATCHDOG_PID="/tmp/zenwall-watchdog.pid"
HOSTS="/etc/hosts"
MARKER_START="# >>> ZENWALL BLOCK START <<<"
MARKER_END="# >>> ZENWALL BLOCK END <<<"

get_block_entries() {
    local entries=""
    while IFS= read -r line; do
        line="${line%%#*}"       # strip comments
        line="${line// /}"       # strip spaces
        [[ -z "$line" ]] && continue
        entries+="0.0.0.0 $line"$'\n'
    done < "$BLOCKLIST"
    echo -n "$entries"
}

inject_hosts() {
    # Remove immutable flag if set
    chattr -i "$HOSTS" 2>/dev/null || true

    # Remove old zenwall block if present
    if grep -q "$MARKER_START" "$HOSTS"; then
        sed -i "/$MARKER_START/,/$MARKER_END/d" "$HOSTS"
    fi

    # Append block entries
    local entries
    entries="$(get_block_entries)"
    {
        echo "$MARKER_START"
        echo -n "$entries"
        echo "$MARKER_END"
    } >> "$HOSTS"

    # Set immutable flag
    chattr +i "$HOSTS"
}

clean_hosts() {
    chattr -i "$HOSTS" 2>/dev/null || true

    if grep -q "$MARKER_START" "$HOSTS"; then
        sed -i "/$MARKER_START/,/$MARKER_END/d" "$HOSTS"
    fi
}

start_watchdog() {
    # Kill existing watchdog if any
    stop_watchdog

    "$SCRIPT_DIR/watchdog.sh" &
    echo $! > "$WATCHDOG_PID"
    disown
}

stop_watchdog() {
    if [[ -f "$WATCHDOG_PID" ]]; then
        local pid
        pid="$(cat "$WATCHDOG_PID")"
        if kill -0 "$pid" 2>/dev/null; then
            kill "$pid" 2>/dev/null || true
            # Wait briefly for it to die
            for _ in 1 2 3; do
                kill -0 "$pid" 2>/dev/null || break
                sleep 0.2
            done
            kill -9 "$pid" 2>/dev/null || true
        fi
        rm -f "$WATCHDOG_PID"
    fi
}

# Mandatory block hours (00:00 - 12:00)
MANDATORY_START=0   # midnight
MANDATORY_END=12    # noon

is_mandatory_hours() {
    local hour
    hour=$(date +%-H)
    (( hour >= MANDATORY_START && hour < MANDATORY_END ))
}

case "${1:-}" in
    start)
        duration_min="${2:-120}"
        end_ts=$(( $(date +%s) + duration_min * 60 ))
        echo "active|$end_ts" > "$STATE_FILE"
        inject_hosts
        start_watchdog
        echo "Zenwall started: ${duration_min}m session (ends $(date -d @"$end_ts" '+%H:%M'))"
        ;;
    stop)
        if is_mandatory_hours; then
            echo "Zenwall: cannot stop during mandatory block (00:00-12:00)"
            exit 1
        fi
        stop_watchdog
        clean_hosts
        echo "idle" > "$STATE_FILE"
        echo "Zenwall stopped: sites unblocked"
        ;;
    enforce)
        # Called to enforce mandatory block
        inject_hosts
        start_watchdog
        echo "mandatory" > "$STATE_FILE"
        ;;
    reinject)
        # Called by watchdog to re-apply blocks
        inject_hosts
        ;;
    status)
        if [[ -f "$STATE_FILE" ]]; then
            cat "$STATE_FILE"
        else
            echo "idle"
        fi
        ;;
    *)
        echo "Usage: zenwall-ctl.sh {start [minutes]|stop|reinject|status}"
        exit 1
        ;;
esac
