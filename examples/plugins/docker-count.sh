#!/usr/bin/env bash
# glowline-name: docker
# glowline-interval: 20
# glowline-zone: right

set -euo pipefail

if ! command -v docker >/dev/null 2>&1; then
    exit 0
fi

count="$(docker ps -q 2>/dev/null | wc -l | tr -d ' ')"
if [ -z "$count" ] || [ "$count" = "0" ]; then
    exit 0
fi

printf '{"op":"pill","source":"plugin.docker","id":"docker","kind":"working","text":"DOCKER %s","zone":"right"}\n' "$count"
