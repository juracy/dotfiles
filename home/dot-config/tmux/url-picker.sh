#!/usr/bin/env bash
# URL Picker for Tmux using fzf and native popup
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

TARGET_PANE="${1:-}"
# Accept TARGET_PANE only if it is a numeric ID or prefixed with %
if [[ "$TARGET_PANE" =~ ^%[0-9]+$ || "$TARGET_PANE" =~ ^[0-9]+$ ]]; then
    PANE_ARG=(-t "$TARGET_PANE")
else
    PANE_ARG=()
fi

# Capture pane scrollback history (up to 5,000 lines)
content=$(tmux capture-pane -J -p "${PANE_ARG[@]}" -S -5000 2>/dev/null || tmux capture-pane -J -p 2>/dev/null || true)

if [[ -z "$content" ]]; then
    tmux display-message "No content found in pane."
    exit 0
fi

# Extract and clean URLs with Python (supports http, https, www, git@, ssh, file)
urls=$(python3 -c '
import sys, re

text = sys.stdin.read()
pattern = r"(?:https?://[a-zA-Z0-9_.-]+|www\.[a-zA-Z0-9_.-]+|git@[a-zA-Z0-9_.-]+:|ssh://[a-zA-Z0-9_.-]+|file:///[^\s<>\"'\''`]+)[^\s<>\"'\''`]*(?<![.,;:?!])"
urls = []
seen = set()

for m in re.finditer(pattern, text):
    u = m.group(0)
    # Strip unbalanced trailing parentheses, brackets, or braces
    while u.endswith(")") and u.count("(") < u.count(")"):
        u = u[:-1]
    while u.endswith("]") and u.count("[") < u.count("]"):
        u = u[:-1]
    while u.endswith("}") and u.count("{") < u.count("}"):
        u = u[:-1]
    u = re.sub(r"[.,;:?!]+$", "", u)
    if u:
        urls.append(u)

# Reverse so most recent URLs appear first and deduplicate
for u in reversed(urls):
    if u not in seen:
        seen.add(u)
        print(u)
' <<< "$content" 2>/dev/null || true)

if [[ -z "$urls" ]]; then
    tmux display-message "No URLs found in pane."
    exit 0
fi

# Open in fzf capturing action keys
out=$(printf "%s\n" "$urls" | fzf \
    --layout=reverse \
    --no-sort \
    --prompt="🔗 URL: " \
    --header="[Enter] Copy | [Ctrl-O] Open in Browser | [Esc] Cancel" \
    --expect=ctrl-o \
    || true)

if [[ -z "$out" ]]; then
    exit 0
fi

key=$(head -n 1 <<< "$out")
selected=$(sed 1d <<< "$out")

if [[ -z "$selected" ]]; then
    exit 0
fi

if [[ "$key" == "ctrl-o" ]]; then
    "$SCRIPT_DIR/open-url.sh" "$selected"
else
    # Copy to Wayland/X11 clipboard with redirected descriptors so the pty closes immediately
    if command -v wl-copy >/dev/null 2>&1; then
        printf "%s" "$selected" | wl-copy >/dev/null 2>&1 || true
    elif command -v xclip >/dev/null 2>&1; then
        printf "%s" "$selected" | xclip -selection clipboard >/dev/null 2>&1 || true
    fi

    # Save to tmux paste buffer
    tmux set-buffer "$selected"

    display_url="$selected"
    if (( ${#display_url} > 100 )); then
        display_url="${display_url:0:97}..."
    fi
    if command -v notify-send >/dev/null 2>&1 \
        && notify-send \
            -u low \
            -e \
            -t 3000 \
            -a tmux \
            -i edit-copy \
            -h string:x-canonical-private-synchronous:tmux-url \
            -- "URL copied" "$display_url" >/dev/null 2>&1; then
        :
    else
        tmux display-message "✓ URL copied: $display_url"
    fi
fi

# Ensure the popup closes cleanly
tmux display-popup -C 2>/dev/null || true
exit 0
