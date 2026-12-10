#!/usr/bin/env bash
# Antigravity CLI status line
# Shows: repo | cwd | git branch | session title | model | context% | cycle mode
# Reads the session JSON context from stdin.

input=$(cat)

mapfile -t fields < <(
  printf '%s' "$input" | jq -r '
    def clean: if . == null then "" else tostring | gsub("[\r\n\t]+"; " ") end;
    (.workspace.current_dir // .cwd | clean),
    (.conversation_title | clean),
    (.model.display_name // .model.id | clean),
    (if .context_window.used_percentage != null then (.context_window.used_percentage | round | tostring) else "" end),
    (.vcs.branch | clean),
    (.cycle_mode | clean)
  ' 2>/dev/null
) || true

cwd=${fields[0]:-}
title=${fields[1]:-}
model=${fields[2]:-}
branch=${fields[4]:-}
ctx_pct=${fields[3]:-}
cycle_mode=${fields[5]:-}

# Repo name: top-level git directory name, falling back to basename of cwd.
repo_name=""
if [ -n "$cwd" ]; then
  toplevel=$(git -C "$cwd" --no-optional-locks rev-parse --show-toplevel 2>/dev/null || true)
  if [ -n "$toplevel" ]; then
    repo_name=$(basename "$toplevel")
  else
    repo_name=$(basename "$cwd")
  fi

  # Current git branch, preferring the JSON payload when provided.
  if [ -z "$branch" ]; then
    branch=$(git -C "$cwd" --no-optional-locks rev-parse --abbrev-ref HEAD 2>/dev/null || true)
  fi
fi

# Truncate very long conversation titles to keep the status line single-line.
max_title_len=50
if [ "${#title}" -gt "$max_title_len" ]; then
  title="${title:0:$((max_title_len - 1))}…"
fi

# Shorten cwd by replacing $HOME with ~
display_cwd=${cwd/#$HOME/\~}

# Colors (consistent with the Claude Code status line palette)
COLOR_REPO=$'\033[2;36m'   # dim cyan
COLOR_DIR=$'\033[2;37m'    # dim white
COLOR_BRANCH=$'\033[2;33m' # dim yellow
COLOR_TITLE=$'\033[32m'    # green (highlighted for quick session identification)
COLOR_MODEL=$'\033[2;35m'  # dim magenta
COLOR_MODE=$'\033[2;34m'   # dim blue
COLOR_CTX_OK=$'\033[2;37m' # dim white
COLOR_CTX_WARN=$'\033[33m' # yellow
COLOR_CTX_HIGH=$'\033[31m' # red
RESET=$'\033[0m'

out=""
append_sep() {
  local color=$1 text=$2
  if [ -n "$out" ]; then
    out+=" ${color}· ${text}${RESET}"
  else
    out+="${color}${text}${RESET}"
  fi
}

[ -n "$repo_name" ] && out="${COLOR_REPO}${repo_name}${RESET}"
if [ -n "$display_cwd" ]; then
  if [ -n "$out" ]; then
    out+=" ${COLOR_DIR}(${display_cwd})${RESET}"
  else
    out="${COLOR_DIR}${display_cwd}${RESET}"
  fi
fi
[ -n "$branch" ] && out+="${out:+ }${COLOR_BRANCH}[${branch}]${RESET}"
[ -n "$title" ] && append_sep "$COLOR_TITLE" "$title"
[ -n "$model" ] && append_sep "$COLOR_MODEL" "$model"

if [ -n "$ctx_pct" ]; then
  ctx_color=$COLOR_CTX_OK
  if [ "$ctx_pct" -ge 90 ] 2>/dev/null; then
    ctx_color=$COLOR_CTX_HIGH
  elif [ "$ctx_pct" -ge 70 ] 2>/dev/null; then
    ctx_color=$COLOR_CTX_WARN
  fi
  append_sep "$ctx_color" "${ctx_pct}%"
fi

[ -n "$cycle_mode" ] && out+="${out:+ }${COLOR_MODE}[${cycle_mode}]${RESET}"

printf '%s\n' "$out"
