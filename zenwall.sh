#!/usr/bin/env bash
# zenwall.sh - Main Waybar module script for Zenwall
# Outputs JSON for waybar's custom module, handles animation
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
STATE_FILE="/tmp/zenwall.state"
WATCHDOG_PID="/tmp/zenwall-watchdog.pid"

# Mandatory block hours (00:00 - 12:00)
MANDATORY_START=0
MANDATORY_END=12

is_mandatory_hours() {
    local hour
    hour=$(date +%-H)
    (( hour >= MANDATORY_START && hour < MANDATORY_END ))
}

# Animation frames (fixed-width for no jitter)
FRAMES=(
    "ZEN |    "
    "ZEN ||   "
    "ZEN |||  "
    "ZEN |||| "
    "ZEN |||||"
)
FRAME_COUNT=${#FRAMES[@]}
frame_idx=0

format_remaining() {
    local secs="$1"
    if (( secs <= 0 )); then
        echo "0m"
        return
    fi
    local hrs=$(( secs / 3600 ))
    local mins=$(( (secs % 3600) / 60 ))
    if (( hrs > 0 )); then
        echo "${hrs}h$(printf '%02d' "$mins")m"
    else
        echo "${mins}m"
    fi
}

ensure_watchdog() {
    # If session is active, make sure watchdog is running
    if [[ -f "$WATCHDOG_PID" ]]; then
        local pid
        pid="$(cat "$WATCHDOG_PID")"
        if kill -0 "$pid" 2>/dev/null; then
            return  # watchdog alive
        fi
    fi
    # Watchdog dead during active session - restart it
    sudo "$SCRIPT_DIR/zenwall-ctl.sh" reinject &>/dev/null || true
    sudo "$SCRIPT_DIR/watchdog.sh" &
    echo $! | sudo tee "$WATCHDOG_PID" > /dev/null
    disown 2>/dev/null || true
}

while true; do
    now=$(date +%s)

    if [[ -f "$STATE_FILE" ]]; then
        state="$(cat "$STATE_FILE")"
    else
        state="idle"
    fi

    # Enforce mandatory block during 00:00-12:00
    if is_mandatory_hours; then
        if [[ "$state" != mandatory && "$state" != active* ]]; then
            sudo "$SCRIPT_DIR/zenwall-ctl.sh" enforce &>/dev/null || true
            state="mandatory"
        fi

        ensure_watchdog

        # Calculate time until noon
        today_noon="$(date -d 'today 12:00' +%s)"
        remaining=$(( today_noon - now ))
        remaining_str="$(format_remaining "$remaining")"
        frame="${FRAMES[$frame_idx]}"
        frame_idx=$(( (frame_idx + 1) % FRAME_COUNT ))

        tooltip="Mandatory block until 12:00\\nCannot be disabled"
        printf '{"text": "%s %s", "tooltip": "%s", "class": "active", "alt": "active"}\n' "$frame" "$remaining_str" "$tooltip"
        sleep 0.5
        continue
    fi

    # Outside mandatory hours: if state is mandatory, clean up
    if [[ "$state" == mandatory ]]; then
        sudo "$SCRIPT_DIR/zenwall-ctl.sh" stop &>/dev/null || true
        state="idle"
    fi

    if [[ "$state" == idle ]]; then
        # Idle state
        tooltip="Click to start a 2h focus session"
        printf '{"text": "ZEN", "tooltip": "%s", "class": "idle", "alt": "idle"}\n' "$tooltip"
    elif [[ "$state" == active* ]]; then
        # Active state: parse end timestamp
        end_ts="${state#active|}"

        if (( now >= end_ts )); then
            # Session expired - stop
            sudo "$SCRIPT_DIR/zenwall-ctl.sh" stop &>/dev/null || true
            tooltip="Session complete! Click to start another"
            printf '{"text": "ZEN", "tooltip": "%s", "class": "idle", "alt": "idle"}\n' "$tooltip"
            sleep 0.5
            continue
        fi

        # Ensure watchdog is running
        ensure_watchdog

        remaining=$(( end_ts - now ))
        remaining_str="$(format_remaining "$remaining")"
        frame="${FRAMES[$frame_idx]}"
        frame_idx=$(( (frame_idx + 1) % FRAME_COUNT ))

        tooltip="Focus session: ${remaining_str} remaining\nClick to end early"
        # Escape for JSON
        tooltip="${tooltip//$'\n'/\\n}"
        printf '{"text": "%s %s", "tooltip": "%s", "class": "active", "alt": "active"}\n' "$frame" "$remaining_str" "$tooltip"
    else
        # Unknown state, reset
        echo "idle" > "$STATE_FILE"
        printf '{"text": "ZEN", "tooltip": "Click to start", "class": "idle", "alt": "idle"}\n'
    fi

    sleep 0.5
done
