#!/usr/bin/env bash
# Claude Code status line
# Shows: repo/worktree name | cwd | git branch | model
# Reads the session JSON context from stdin.

input=$(cat)

cwd=$(echo "$input" | jq -r '.workspace.current_dir // .cwd // empty')
model=$(echo "$input" | jq -r '.model.display_name // empty')

# Repo/worktree name: prefer the JSON-provided worktree name (set when the
# session runs inside a `--worktree` session), otherwise fall back to the
# name of the git top-level directory (matches the workspace convention
# `<repo>` for main and `<repo>-<slug>` for other worktrees).
worktree_name=$(echo "$input" | jq -r '.worktree.name // empty')

if [ -n "$worktree_name" ]; then
  repo_name="$worktree_name"
else
  toplevel=$(git -C "$cwd" --no-optional-locks rev-parse --show-toplevel 2>/dev/null)
  if [ -n "$toplevel" ]; then
    repo_name=$(basename "$toplevel")
  else
    repo_name=$(basename "$cwd")
  fi
fi

# Current git branch, if inside a repo.
branch=$(git -C "$cwd" --no-optional-locks rev-parse --abbrev-ref HEAD 2>/dev/null)

# Colors (dim, terminal-friendly since the status line renders dimmed).
COLOR_REPO='\033[2;36m'   # dim cyan
COLOR_DIR='\033[2;37m'    # dim white
COLOR_BRANCH='\033[2;33m' # dim yellow
COLOR_MODEL='\033[2;35m'  # dim magenta
RESET='\033[0m'

# Shorten cwd by replacing $HOME with ~
display_cwd=${cwd/#$HOME/\~}

out=""
[ -n "$repo_name" ] && out="${COLOR_REPO}${repo_name}${RESET}"
if [ -n "$display_cwd" ]; then
  [ -n "$out" ] && out="$out ${COLOR_DIR}(${display_cwd})${RESET}" || out="${COLOR_DIR}${display_cwd}${RESET}"
fi
[ -n "$branch" ] && out="$out ${COLOR_BRANCH}[${branch}]${RESET}"
[ -n "$model" ] && out="$out ${COLOR_MODEL}· ${model}${RESET}"

printf "%b\n" "$out"
