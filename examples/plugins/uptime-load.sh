#!/usr/bin/env bash
# glowline-name: load
# glowline-interval: 30
# glowline-zone: right

set -euo pipefail

load_one="$(sysctl -n vm.loadavg 2>/dev/null | awk '{print $2}')"
if [ -n "$load_one" ]; then
    printf 'LOAD %s\n' "$load_one"
fi
