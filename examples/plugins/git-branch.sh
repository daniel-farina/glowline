#!/usr/bin/env bash
# glowline-name: git-branch
# glowline-interval: 15
# glowline-zone: left

set -euo pipefail

repo_dir="${GLOWLINE_GIT_DIR:-$PWD}"
if ! git -C "$repo_dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    exit 0
fi

branch="$(git -C "$repo_dir" symbolic-ref --short HEAD 2>/dev/null || git -C "$repo_dir" rev-parse --short HEAD 2>/dev/null || true)"
if [ -z "$branch" ]; then
    exit 0
fi

dirty=""
if [ -n "$(git -C "$repo_dir" status --porcelain 2>/dev/null)" ]; then
    dirty="*"
fi

printf 'GIT %s%s\n' "$branch" "$dirty"
