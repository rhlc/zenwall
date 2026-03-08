# Zenwall

A Waybar module that blocks distracting websites during focus sessions using `/etc/hosts` manipulation, with anti-tampering protection to keep you honest.

![Active state](https://img.shields.io/badge/ZEN_%7C%7C%7C__1h42m-30D158?style=flat-square&logo=data:image/png;base64,) ![Idle state](https://img.shields.io/badge/ZEN-888?style=flat-square)

## How It Works

```
Click ZEN in waybar
    → sudo writes blocked domains to /etc/hosts
    → sets chattr +i (immutable flag) so even root can't casually edit it
    → spawns a watchdog daemon that re-applies blocks every 3s if tampered with
    → animated progress bar counts down your focus session
    → after 2 hours, everything is cleaned up automatically
```

### Anti-Tampering

The whole point is to make unblocking *annoying enough* to break impulse:

1. `/etc/hosts` gets the immutable flag (`chattr +i`) — can't edit without removing it first
2. A watchdog checks every 3 seconds and re-applies the flag + block entries if removed
3. The main script detects a killed watchdog and restarts it
4. To defeat it you'd need to: kill watchdog → `chattr -i` → edit hosts — all within 3 seconds. Enough friction to snap out of autopilot.

### Mandatory Block

Sites are **always blocked from midnight to noon** — no click required, no way to disable. The module auto-enforces this on every loop iteration.

## Installation

### 1. Copy files to waybar config

```bash
mkdir -p ~/.config/waybar/zenwall
cp zenwall.sh zenwall-ctl.sh zenwall-toggle.sh watchdog.sh blocklist.txt \
   ~/.config/waybar/zenwall/
chmod +x ~/.config/waybar/zenwall/*.sh
```

### 2. Add sudoers entry (passwordless sudo for zenwall only)

```bash
echo 'YOUR_USERNAME ALL=(root) NOPASSWD: /home/YOUR_USERNAME/.config/waybar/zenwall/zenwall-ctl.sh, /home/YOUR_USERNAME/.config/waybar/zenwall/watchdog.sh' \
  | sudo tee /etc/sudoers.d/zenwall > /dev/null
sudo chmod 440 /etc/sudoers.d/zenwall
```

Replace `YOUR_USERNAME` with your actual username.

### 3. Add module to waybar config

In `~/.config/waybar/config.jsonc`, add `"custom/zenwall"` to your `modules-left` array:

```jsonc
"modules-left": [
    "hyprland/workspaces",
    "custom/zenwall",
    "hyprland/window"
],
```

And add the module definition:

```jsonc
"custom/zenwall": {
    "format": "{}",
    "return-type": "json",
    "exec": "$HOME/.config/waybar/zenwall/zenwall.sh",
    "on-click": "$HOME/.config/waybar/zenwall/zenwall-toggle.sh",
    "restart-interval": 0,
    "tooltip": true
}
```

### 4. Add styles to waybar CSS

In `~/.config/waybar/style.css`:

```css
/* Zenwall focus module */
#custom-zenwall {
  font-family: 'JetBrains Mono', 'SF Mono', 'Fira Code', monospace;
  font-size: 12px;
  padding: 0 8px;
  border-radius: 6px;
}

#custom-zenwall.idle {
  color: rgba(255, 255, 255, 0.55);
}

#custom-zenwall.active {
  color: rgba(48, 209, 88, 0.95);
  background-color: rgba(48, 209, 88, 0.1);
  animation: zenwall-pulse 2s ease-in-out infinite;
}

@keyframes zenwall-pulse {
  from { background-color: rgba(48, 209, 88, 0.08); }
  50%  { background-color: rgba(48, 209, 88, 0.16); }
  to   { background-color: rgba(48, 209, 88, 0.08); }
}
```

### 5. Restart waybar

```bash
killall waybar && waybar &
```

## Usage

| Action | Result |
|---|---|
| Click **ZEN** (idle) | Starts a 2-hour focus session, blocks sites |
| Click **ZEN** (active) | Ends session early, unblocks sites |
| Click **ZEN** (00:00–12:00) | Shows notification — mandatory block, can't disable |

### Waybar Display

- **Idle:** `ZEN` (dim white)
- **Active:** `ZEN |||   1h42m` (green, animated progress bar)
- **Mandatory:** Same as active, counts down to noon

## Configuration

### Edit blocked sites

Edit `blocklist.txt` — one domain per line, `#` for comments:

```
youtube.com
www.youtube.com
reddit.com
www.reddit.com
instagram.com
www.instagram.com
```

Changes apply on the next session start (or next watchdog cycle if active).

### Change session duration

Edit `zenwall-toggle.sh` — change the `120` (minutes) in the start command:

```bash
sudo "$SCRIPT_DIR/zenwall-ctl.sh" start 120  # ← change this number
```

### Change mandatory hours

Edit the variables at the top of both `zenwall.sh` and `zenwall-ctl.sh`:

```bash
MANDATORY_START=0   # midnight (0-23)
MANDATORY_END=12    # noon (0-23)
```

## File Overview

| File | Runs as | Purpose |
|---|---|---|
| `zenwall.sh` | user | Main waybar module — reads state, outputs JSON, runs animation |
| `zenwall-toggle.sh` | user | On-click handler — toggles sessions via sudo |
| `zenwall-ctl.sh` | root | Privileged controller — `/etc/hosts` ops, `chattr`, watchdog management |
| `watchdog.sh` | root | Anti-tamper daemon — checks and re-applies blocks every 3s |
| `blocklist.txt` | — | User-editable domain list |

### State file

`/tmp/zenwall.state` contains one of:
- `idle` — no active session
- `active|<unix_timestamp>` — session active, timestamp is end time
- `mandatory` — mandatory block period active

## Dependencies

- **waybar** (obviously)
- **bash** 4+
- **e2fsprogs** (provides `chattr`/`lsattr` — almost certainly already installed)
- A monospace font (JetBrains Mono, SF Mono, or Fira Code recommended)
- `notify-send` (optional, for click feedback during mandatory hours)

## License

MIT
