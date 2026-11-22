#!/usr/bin/env bash
# Aplica os dotfiles com GNU Stow.
#
#   - Núcleo: todo diretório *.package na raiz do repo é sempre aplicado.
#   - Extras: pacotes opcionais em extras/*.package, aplicados só se listados
#     (um nome por linha, sem o sufixo .package; '#' comenta) no arquivo local
#     da máquina, fora do repo:
#         ${XDG_CONFIG_HOME:-~/.config}/dotfiles/extras
#
# Uso: ./install.sh [-n] [-D] [-l]
#   -n  simulação (não altera nada)
#   -D  remove (unstow) núcleo + extras listados, em vez de aplicar
#   -l  lista os extras disponíveis e quais estão habilitados nesta máquina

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
  echo "Extras (habilitar em $extras_file):"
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
echo "Núcleo: ${core[*]}"
stow "${simulate[@]}" -v "$action" -t "$HOME" "${core[@]}"

mapfile -t extras < <(enabled_extras)
pkgs=()
for name in "${extras[@]}"; do
  if [ -d "extras/$name.package" ]; then
    pkgs+=("$name.package")
  else
    echo "AVISO: extra '$name' listado em $extras_file não existe em extras/" >&2
  fi
done

if [ ${#pkgs[@]} -gt 0 ]; then
  echo "Extras: ${pkgs[*]}"
  stow "${simulate[@]}" -v "$action" -d "$repo/extras" -t "$HOME" "${pkgs[@]}"
else
  echo "Extras: nenhum habilitado ($extras_file)"
fi
