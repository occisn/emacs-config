#!/bin/bash
# WSL launcher: runs mdview.py with Windows Python (see README.md, "Design").
here=$(dirname "$(readlink -f "$0")")
python="$(cat "$HOME/.config/mdview-python")" || exit 1
args=()
for arg in "$@"; do
  # make relative paths absolute: Windows does not know the WSL folder
  if [[ $arg != -* && -e $arg ]]; then arg=$(realpath -s -- "$arg"); fi
  args+=("$arg")
done
if [[ $# -eq 0 ]]; then args=("$PWD"); fi
cd /mnt/c && exec "$python" "$(wslpath -w "$here/mdview.py")" "${args[@]}"
