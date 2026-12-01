#!/usr/bin/env bash
# Apply the dotfiles with GNU Stow (requires GNU Stow >= 2.4 for --dotfiles on directories).
#
#   - Core: the `home/` package at the repo root is always stowed.
#   - Extras: optional packages in `extras/<name>/`, stowed only when listed
#     (one name per line; '#' starts a comment) in the machine-local file,
#     kept outside the repo:
#         ${XDG_CONFIG_HOME:-~/.config}/dotfiles/extras
#
# Usage: ./install.sh [-n] [-D] [-l] [-m]
#   -n  dry run (change nothing)
#   -D  unstow core + listed extras instead of stowing them
#   -l  list available extras and which ones are enabled on this machine
#   -m  migrate a machine from the legacy `*.package` layout (removes old/broken
#       symlinks in $HOME, moves leftover git-ignored files into `home/`/`extras/`,
#       and applies the new layout; combine with -n to preview)

set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
extras_file="${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/extras"
action=-R
simulate=()
migrate=0

check_stow_version() {
  local ver major minor
  ver=$(stow --version | grep -oE '[0-9]+\.[0-9]+' | head -n1 || true)
  major=${ver%%.*}
  minor=${ver#*.}
  if [ -z "$ver" ] || [ "$major" -lt 2 ] || { [ "$major" -eq 2 ] && [ "$minor" -lt 4 ]; }; then
    echo "ERROR: GNU Stow >= 2.4 is required for --dotfiles on directories (found: ${ver:-unknown})." >&2
    exit 1
  fi
}

enabled_extras() {
  [ -f "$extras_file" ] || return 0
  sed -e 's/#.*//' -e 's/[[:space:]]//g' "$extras_file" | grep -v '^$' || true
}

list_extras() {
  local enabled name
  enabled=$(enabled_extras)
  echo "Extras (enable them in $extras_file):"
  for d in "$repo"/extras/*/; do
    [ -d "$d" ] || continue
    name=$(basename "$d")
    [[ "$name" == *.package ]] && continue
    if grep -qx "$name" <<<"$enabled"; then echo "  [x] $name"; else echo "  [ ] $name"; fi
  done
}

is_legacy_link() {
  local target
  target=$(readlink -m -- "$1")
  case "$target" in
    "$repo"/*.package|"$repo"/*.package/*|"$repo"/extras/*.package|"$repo"/extras/*.package/*)
      return 0 ;;
    *)
      return 1 ;;
  esac
}

migrate_legacy() {
  local dry_run=${#simulate[@]}
  local prefix=""
  [ "$dry_run" -gt 0 ] && prefix="[dry-run] "

  echo "=== Migrating from legacy *.package layout ==="

  # 1. Remove symlinks in $HOME pointing to old *.package paths (broken or still valid)
  local -A seen=()
  local -a search_specs=(
    "$HOME:1"
    "$HOME/.gnupg:2"
    "$HOME/.config:4"
    "$HOME/.claude:3"
    "$HOME/.agents:2"
    "$HOME/.local:2"
    "$HOME/.local/bin:2"
    "$HOME/.local/share/applications:2"
    "$HOME/.local/share/zsh:2"
    "$HOME/.local/share/icons/hicolor:4"
  )

  local removed_links=0 spec dir depth link
  for spec in "${search_specs[@]}"; do
    dir=${spec%:*}
    depth=${spec##*:}
    [ -d "$dir" ] || continue
    # Do not descend into a directory that is itself a symlink (top-level handles it)
    if [ "$dir" != "$HOME" ] && [ -L "$dir" ]; then
      continue
    fi
    while IFS= read -r -d '' link; do
      [ -n "${seen[$link]+x}" ] && continue
      seen[$link]=1
      if is_legacy_link "$link"; then
        echo "  ${prefix}UNLINK: ${link#"$HOME"/}"
        if [ "$dry_run" -eq 0 ]; then
          rm -- "$link"
        fi
        removed_links=$((removed_links + 1))
      fi
    done < <(find "$dir" -maxdepth "$depth" -type l -print0 2>/dev/null)
  done

  if [ "$removed_links" -eq 0 ]; then
    echo "  No legacy symlinks found in $HOME."
  fi

  # 2. Move leftover git-ignored/untracked files from old *.package dirs into new layout
  local -a mappings=(
    "config.package/.config:home/dot-config"
    "local.package/.local:home/dot-local"
    "zsh.package/.local:home/dot-local"
    "assets.package/.assets:home/dot-assets"
    "home.package/.gnupg:home/dot-gnupg"
    "extras/claude.package/.claude:extras/claude/dot-claude"
    "extras/agents.package/.agents:extras/agents/dot-agents"
    "extras/netflix-chrome.package/.local:extras/netflix-chrome/dot-local"
  )

  local moved_files=0 skipped_files=0 pair src dst f rel dest
  local -A will_move=()
  for pair in "${mappings[@]}"; do
    src=${pair%%:*}
    dst=${pair#*:}
    [ -d "$src" ] || continue
    while IFS= read -r -d '' f; do
      rel=${f#"$src"/}
      dest="$dst/$rel"
      if [ -e "$dest" ] || [ -L "$dest" ]; then
        echo "  ${prefix}SKIP (already exists): $f -> $dest"
        skipped_files=$((skipped_files + 1))
      else
        echo "  ${prefix}MOVE: $f -> $dest"
        will_move[$f]=1
        if [ "$dry_run" -eq 0 ]; then
          mkdir -p -- "$(dirname "$dest")"
          mv -- "$f" "$dest"
        fi
        moved_files=$((moved_files + 1))
      fi
    done < <(find "$src" -mindepth 1 \( -type f -o -type l \) -print0)
  done

  if [ "$moved_files" -eq 0 ] && [ "$skipped_files" -eq 0 ]; then
    echo "  No leftover files found in legacy *.package directories."
  fi

  # 3. Clean up empty legacy *.package directories (never delete non-empty ones)
  local pkg
  local -a leftovers=()
  shopt -s nullglob
  for pkg in *.package extras/*.package; do
    [ -d "$pkg" ] || continue
    if [ "$dry_run" -eq 0 ]; then
      find "$pkg" -depth -type d -empty -delete
    fi
    if [ -d "$pkg" ]; then
      leftovers=()
      while IFS= read -r -d '' f; do
        if [ "$dry_run" -gt 0 ] && [ -n "${will_move[$f]+x}" ]; then
          continue
        fi
        leftovers+=("$f")
      done < <(find "$pkg" \( -type f -o -type l \) -print0 2>/dev/null)
      if [ ${#leftovers[@]} -gt 0 ]; then
        echo "  WARNING: '$pkg' still contains unmigrated files (review and remove manually):" >&2
        printf '    %s\n' "${leftovers[@]}" >&2
      elif [ "$dry_run" -gt 0 ]; then
        echo "  ${prefix}RMDIR: $pkg"
      fi
    else
      echo "  RMDIR: $pkg"
    fi
  done
  shopt -u nullglob

  if [ "$dry_run" -gt 0 ]; then
    echo "=== Dry run complete. Run './install.sh -m' to execute migration and apply dotfiles. ==="
    exit 0
  fi
  echo "=== Legacy cleanup complete; applying new layout ==="
}

while getopts "nDlm" opt; do
  case $opt in
    n) simulate=(-n) ;;
    D) action=-D ;;
    l) list_extras; exit 0 ;;
    m) migrate=1 ;;
    *) sed -n '2,17p' "$0"; exit 2 ;;
  esac
done

if [ "$migrate" -eq 1 ] && [ "$action" = "-D" ]; then
  echo "ERROR: -m (migrate) cannot be combined with -D (unstow)." >&2
  exit 2
fi

check_stow_version

cd "$repo"

if [ "$migrate" -eq 1 ]; then
  migrate_legacy
elif [ "$action" != "-D" ]; then
  shopt -s nullglob
  legacy_dirs=(*.package extras/*.package)
  shopt -u nullglob
  if [ ${#legacy_dirs[@]} -gt 0 ]; then
    echo "WARNING: legacy package directories detected (${legacy_dirs[*]})." >&2
    echo "         Run './install.sh -m -n' to preview migration or './install.sh -m' to migrate." >&2
  fi
fi

mapfile -t extras < <(enabled_extras)
pkgs=()
for name in "${extras[@]}"; do
  if [ -d "extras/$name" ]; then
    pkgs+=("$name")
  else
    echo "WARNING: extra '$name' listed in $extras_file does not exist in extras/" >&2
  fi
done

if [ "$action" = "-D" ]; then
  # Unstow extras before home so home never sees nested extras/ links when folding dirs.
  if [ ${#pkgs[@]} -gt 0 ]; then
    echo "Extras: ${pkgs[*]}"
    stow "${simulate[@]}" --dotfiles -v -D -d "$repo/extras" -t "$HOME" "${pkgs[@]}"
  else
    echo "Extras: none enabled ($extras_file)"
  fi
  echo "Core: home"
  stow "${simulate[@]}" --dotfiles -v -D -t "$HOME" home
else
  # Unstow extras first during a real restow so `stow -R home` (whose stow dir is $repo,
  # an ancestor of $repo/extras) never attempts to re-fold shared dirs like ~/.local/bin
  # into extras/.
  if [ ${#pkgs[@]} -gt 0 ] && [ ${#simulate[@]} -eq 0 ]; then
    stow --dotfiles -D -d "$repo/extras" -t "$HOME" "${pkgs[@]}"
  fi

  if [ ${#simulate[@]} -eq 0 ]; then
    # Ensure shared XDG directories exist as real dirs so `home` and `extras/*`
    # (stowed from different -d dirs) don't conflict via tree-folding on fresh machines.
    mkdir -p "$HOME/.config" "$HOME/.local/bin" "$HOME/.local/share/applications"
  fi

  echo "Core: home"
  stow "${simulate[@]}" --dotfiles -v -R -t "$HOME" home

  if [ ${#pkgs[@]} -gt 0 ]; then
    echo "Extras: ${pkgs[*]}"
    if [ ${#simulate[@]} -eq 0 ]; then
      stow --dotfiles -v -S -d "$repo/extras" -t "$HOME" "${pkgs[@]}"
    else
      stow "${simulate[@]}" --dotfiles -v -R -d "$repo/extras" -t "$HOME" "${pkgs[@]}"
    fi
  else
    echo "Extras: none enabled ($extras_file)"
  fi
fi
