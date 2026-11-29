#!/usr/bin/env bash
set -euo pipefail

SAVE_DIR="${DMS_SCREENSHOT_DIR:-$HOME/Pictures/Screenshots}"
MODE="region"
MODE_SET=0
EDIT=1
USER_FORMAT=""
USER_FILENAME=""
EXTRA_ARGS=()

usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS] [MODE] [-- DMS_ARGS...]

Capture a screenshot with dms and optionally annotate it in satty.

Modes (default: region):
  region, full, all, output, window, last, scroll

Options:
  -e, --edit      Open capture in satty for annotation (default)
  -n, --no-edit   Save and copy directly via dms without opening satty
  -h, --help      Show this help message

Additional 'dms screenshot' options (e.g. -d, --filename, --no-confirm, --cursor=on) are forwarded.
EOF
}

require_value() {
    if [[ "$2" -lt 2 ]]; then
        printf 'Error: option %s requires a value\n' "$1" >&2
        exit 2
    fi
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -e|--edit)
            EDIT=1
            shift
            ;;
        -n|--no-edit)
            EDIT=0
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        -d|--dir)
            require_value "$1" "$#"
            SAVE_DIR="$2"
            shift 2
            ;;
        --dir=*|-d=*)
            SAVE_DIR="${1#*=}"
            shift
            ;;
        --filename)
            require_value "$1" "$#"
            USER_FILENAME="$2"
            shift 2
            ;;
        --filename=*)
            USER_FILENAME="${1#*=}"
            shift
            ;;
        -f|--format)
            require_value "$1" "$#"
            USER_FORMAT="$2"
            shift 2
            ;;
        --format=*|-f=*)
            USER_FORMAT="${1#*=}"
            shift
            ;;
        --cursor|--hud|-o|--output|-q|--quality|--interval|-c|--config)
            require_value "$1" "$#"
            EXTRA_ARGS+=("$1" "$2")
            shift 2
            ;;
        --cursor=*|--hud=*|--output=*|-o=*|--quality=*|-q=*|--interval=*|--config=*|-c=*)
            EXTRA_ARGS+=("$1")
            shift
            ;;
        region|full|all|output|window|last|scroll)
            if [[ "$MODE_SET" -eq 1 ]]; then
                printf 'Error: multiple modes specified (%s and %s)\n' "$MODE" "$1" >&2
                exit 2
            fi
            MODE="$1"
            MODE_SET=1
            shift
            ;;
        --)
            shift
            EXTRA_ARGS+=("$@")
            break
            ;;
        -*)
            EXTRA_ARGS+=("$1")
            shift
            ;;
        *)
            printf 'Error: unknown mode or argument: %s\n' "$1" >&2
            usage >&2
            exit 2
            ;;
    esac
done

[[ "$SAVE_DIR" != "/" ]] && SAVE_DIR="${SAVE_DIR%/}"

command -v dms >/dev/null 2>&1 || { printf 'Error: dms not found in PATH\n' >&2; exit 127; }

mkdir -p "$SAVE_DIR"

if [[ "$EDIT" -eq 0 ]]; then
    DMS_CMD=(dms screenshot "$MODE" -d "$SAVE_DIR")
    if [[ -n "$USER_FORMAT" ]]; then
        DMS_CMD+=(-f "$USER_FORMAT")
    fi
    if [[ -n "$USER_FILENAME" ]]; then
        DMS_CMD+=(--filename "$USER_FILENAME")
    else
        EXT="${USER_FORMAT:-png}"
        [[ "$EXT" == "jpeg" ]] && EXT="jpg"
        DMS_CMD+=(--filename "screenshot_$(date +'%Y-%m-%d_%H-%M-%S').${EXT}")
    fi
    exec "${DMS_CMD[@]}" "${EXTRA_ARGS[@]}"
fi

command -v satty >/dev/null 2>&1 || { printf 'Error: satty not found in PATH\n' >&2; exit 127; }
command -v wl-copy >/dev/null 2>&1 || { printf 'Error: wl-copy not found in PATH\n' >&2; exit 127; }

TMP_IMG=""
cleanup() {
    [[ -n "$TMP_IMG" ]] && rm -f "$TMP_IMG"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

TMP_IMG=$(mktemp --suffix=.png)

# Capture to a temp PNG file (preserving alpha and avoiding large uncompressed PPMs)
# so pressing Esc cancels cleanly without launching satty
dms_status=0
dms screenshot "$MODE" \
    --stdout \
    --no-file \
    --no-clipboard \
    --no-notify \
    -f png \
    "${EXTRA_ARGS[@]}" > "$TMP_IMG" || dms_status=$?

if [[ "$dms_status" -ne 0 ]]; then
    exit "$dms_status"
fi

if [[ -s "$TMP_IMG" ]]; then
    if [[ -n "$USER_FILENAME" ]]; then
        OUT_PATH="$SAVE_DIR/$USER_FILENAME"
    else
        OUT_PATH="$SAVE_DIR/screenshot_%Y-%m-%d_%H-%M-%S.png"
    fi
    satty -f "$TMP_IMG" \
        --early-exit=all \
        --save-after-copy \
        --copy-command "wl-copy" \
        --actions-on-enter save-to-clipboard \
        -o "$OUT_PATH"
fi
