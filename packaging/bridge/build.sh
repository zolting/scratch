#!/usr/bin/env bash
# Freeze the agent bridge with its own Python. Writes dist/bridge/scratch-bridge, or to a
# new folder given.
set -euo pipefail
cd "$(dirname "$0")/../.."
dest=${1:-dist/bridge}
# Only its own output is ever replaced.
if [[ $# -gt 0 && -e $dest ]]; then
  echo "$dest already exists." >&2
  exit 1
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
"${PYTHON:-python3}" -m venv "$tmp/venv"
"$tmp/venv/bin/pip" --disable-pip-version-check install --quiet --only-binary :all: --require-hashes \
  -r packaging/bridge/requirements.txt
"$tmp/venv/bin/pyinstaller" --noconfirm --log-level WARN --onedir --noupx --name scratch-bridge \
  --paths tools --exclude-module ssl --exclude-module _hashlib \
  --workpath "$tmp/work" --specpath "$tmp" --distpath "$tmp/dist" packaging/bridge/entry.py
mkdir -p "$(dirname "$dest")"
rm -rf "$dest"
mv "$tmp/dist/scratch-bridge" "$dest"
"$dest/scratch-bridge" --help >/dev/null
