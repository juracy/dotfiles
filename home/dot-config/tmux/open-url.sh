#!/usr/bin/env bash
# Open a URL in the default browser silently and show a discreet desktop notification.
set -euo pipefail

url="${1:-}"
if [[ -z "$url" ]]; then
    exit 0
fi

if [[ "$url" =~ ^www\. ]]; then
    url="https://$url"
fi

# Detach and silence stdout/stderr so tmux run-shell does not enter view mode
# (e.g., Chrome prints a localized "Opening in existing browser session." line to stdout).
if command -v setsid >/dev/null 2>&1; then
    setsid -f xdg-open "$url" </dev/null >/dev/null 2>&1
else
    nohup xdg-open "$url" </dev/null >/dev/null 2>&1 &
fi

display_url="$url"
if (( ${#display_url} > 100 )); then
    display_url="${display_url:0:97}..."
fi

if command -v notify-send >/dev/null 2>&1 \
    && notify-send \
        -u low \
        -e \
        -t 3000 \
        -a tmux \
        -i web-browser \
        -h string:x-canonical-private-synchronous:tmux-url \
        -- "Opening URL" "$display_url" >/dev/null 2>&1; then
    exit 0
fi

tmux display-message "Opening URL: $display_url" >/dev/null 2>&1 || true
