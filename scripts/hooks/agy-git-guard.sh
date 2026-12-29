#!/usr/bin/env bash
# Antigravity (AGY) lifecycle hook wrapper for git commit boundary & worktree clean guard.
# Handles SessionStart, PreInvocation, PreToolUse, PostToolUse, Stop.
set -u

d="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if ! command -v python3 >/dev/null 2>&1; then
  printf '{}\n'
  exit 0
fi

exec python3 -B -I "$d/agy-git-guard.py"
