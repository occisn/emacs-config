#!/bin/bash
# Run once per machine, from WSL: private Windows Python environment in
# %LOCALAPPDATA%\mdview\venv, and `mdview` command in ~/.local/bin.
set -euo pipefail
here=$(dirname "$(readlink -f "$0")")
cd /mnt/c
appdata=$(cmd.exe /c 'echo %LOCALAPPDATA%' | tr -d '\r')
py.exe -3 -m venv "$appdata\\mdview\\venv"
python="$(wslpath "$appdata")/mdview/venv/Scripts/python.exe"
"$python" -m pip install --quiet --disable-pip-version-check \
  -r "$(wslpath -w "$here/requirements.txt")"
mkdir -p ~/.config ~/.local/bin
echo "$python" > ~/.config/mdview-python
ln -sfn "$here/mdview.sh" ~/.local/bin/mdview
echo "Installed: mdview"
