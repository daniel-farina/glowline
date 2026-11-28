#!/usr/bin/env bash
# glowline-name: now-playing
# glowline-interval: 10
# glowline-zone: center

set -euo pipefail

track=""

if pgrep -xq "Spotify"; then
    track="$(osascript -e 'tell application "Spotify" to if player state is playing then return (artist of current track) & " - " & (name of current track)' 2>/dev/null || true)"
fi

if [ -z "$track" ] && pgrep -xq "Music"; then
    track="$(osascript -e 'tell application "Music" to if player state is playing then return (artist of current track) & " - " & (name of current track)' 2>/dev/null || true)"
fi

if [ -n "$track" ]; then
    printf '%s\n' "$track"
fi
