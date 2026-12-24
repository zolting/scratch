#!/usr/bin/env bash
# Freeze the agent bridge with its own Python. Writes dist/bridge/scratch-bridge.
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
"${PYTHON:-python3}" -m venv "$tmp/venv"
"$tmp/venv/bin/pip" --disable-pip-version-check install --quiet --only-binary :all: --require-hashes \
  -r packaging/bridge/requirements.txt
"$tmp/venv/bin/pyinstaller" --noconfirm --log-level WARN --onedir --noupx --name scratch-bridge \
  --paths tools --exclude-module ssl --exclude-module _hashlib \
  --workpath "$tmp/work" --specpath "$tmp" --distpath "$tmp/dist" packaging/bridge/entry.py
mkdir -p dist
rm -rf dist/bridge
mv "$tmp/dist/scratch-bridge" dist/bridge
dist/bridge/scratch-bridge --help >/dev/null
