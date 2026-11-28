function mdview() {
  if [[ -z "$1" ]]; then
    echo "uso: mdview <arquivo.md|arquivo.adoc>" >&2
    return 1
  fi

  local kitty_socket=""
  if [[ -n "$TMUX" ]]; then
    local tmux_env candidate
    tmux_env=$(tmux show-environment KITTY_LISTEN_ON 2>/dev/null)
    if [[ "$tmux_env" == KITTY_LISTEN_ON=* ]]; then
      candidate="${tmux_env#KITTY_LISTEN_ON=}"
      [[ -S "${candidate#unix:}" ]] && kitty_socket="$candidate"
    fi
    if [[ -z "$kitty_socket" && -n "$KITTY_LISTEN_ON" && -S "${KITTY_LISTEN_ON#unix:}" ]]; then
      kitty_socket="$KITTY_LISTEN_ON"
    fi
  fi

  if [[ -n "$kitty_socket" ]]; then
    case "$1" in
      *.adoc)
        kitty @ --to "$kitty_socket" launch --type=overlay --cwd="$PWD" --env "PATH=$PATH" -- \
          sh -c 'downdoc -o - "$1" | mdfried -' _ "$1"
        ;;
      *)
        kitty @ --to "$kitty_socket" launch --type=overlay --cwd="$PWD" --env "PATH=$PATH" -- \
          mdfried "$@"
        ;;
    esac
  else
    case "$1" in
      *.adoc) downdoc -o - "$1" | mdfried - ;;
      *) mdfried "$@" ;;
    esac
  fi
}
