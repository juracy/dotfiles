#!/usr/bin/env bash
# Apply the dotfiles with GNU Stow.
#
#   - Core: every *.package directory at the repo root is always stowed.
#   - Extras: optional packages in extras/*.package, stowed only when listed
#     (one name per line, without the .package suffix; '#' starts a comment)
#     in the machine-local file, kept outside the repo:
#         ${XDG_CONFIG_HOME:-~/.config}/dotfiles/extras
#
# Usage: ./install.sh [-n] [-D] [-l]
#   -n  dry run (change nothing)
#   -D  unstow core + listed extras instead of stowing them
#   -l  list available extras and which ones are enabled on this machine

set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
extras_file="${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/extras"
action=-R
simulate=()

enabled_extras() {
  [ -f "$extras_file" ] || return 0
  sed -e 's/#.*//' -e 's/[[:space:]]//g' "$extras_file" | grep -v '^$' || true
}

list_extras() {
  local enabled name
  enabled=$(enabled_extras)
  echo "Extras (enable them in $extras_file):"
  for d in "$repo"/extras/*.package; do
    name=$(basename "$d" .package)
    if grep -qx "$name" <<<"$enabled"; then echo "  [x] $name"; else echo "  [ ] $name"; fi
  done
}

while getopts "nDl" opt; do
  case $opt in
    n) simulate=(-n) ;;
    D) action=-D ;;
    l) list_extras; exit 0 ;;
    *) sed -n '2,15p' "$0"; exit 2 ;;
  esac
done

cd "$repo"
core=(*.package)
echo "Core: ${core[*]}"
stow "${simulate[@]}" -v "$action" -t "$HOME" "${core[@]}"

mapfile -t extras < <(enabled_extras)
pkgs=()
for name in "${extras[@]}"; do
  if [ -d "extras/$name.package" ]; then
    pkgs+=("$name.package")
  else
    echo "WARNING: extra '$name' listed in $extras_file does not exist in extras/" >&2
  fi
done

if [ ${#pkgs[@]} -gt 0 ]; then
  echo "Extras: ${pkgs[*]}"
  stow "${simulate[@]}" -v "$action" -d "$repo/extras" -t "$HOME" "${pkgs[@]}"
else
  echo "Extras: none enabled ($extras_file)"
fi
