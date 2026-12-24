#!/usr/bin/env bash
set -euo pipefail
tag=${1:?version tag}
channel=${2:?Stable or Nightly}
arch=$(uname -m)
case "$arch" in
  x86_64) name=x86_64; sha=617aa77314d57c8b8e4fae9c3f0b35af7b30d5529cb69e98f64f92510ed98a46 ;;
  aarch64) name=arm64; sha=9a72a744d221576c9347ec074243acc5c3c7568896b12714e0e82e9f0bf47900 ;;
  *) exit 1 ;;
esac
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
wget --timeout=20 --tries=3 -qO "$tmp/runtime" "https://github.com/AppImage/type2-runtime/releases/download/continuous/runtime-$arch"
echo "$sha  $tmp/runtime" | sha256sum -c -
app=$tmp/AppDir
mkdir -p "$app" dist
bash packaging/bridge/build.sh
install -m755 "${SCRATCH_BINARY:-scratch}" "$app/scratch"
install -m755 packaging/linux/updater.py "$app/AppRun"
cp packaging/linux/update.pub /usr/local/lib/libwgpu_native.so "$app/"
cp -a dist/bridge "$app/bridge"
cp docs/images/icon.png "$app/scratch.png"
ln -s scratch.png "$app/.DirIcon"
printf '%s %s\n' "$tag" "$channel" > "$app/version"
cat > "$app/scratch.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Scratch
Exec=AppRun
Icon=scratch
Categories=Utility;TextEditor;
EOF
mksquashfs "$app" "$tmp/fs" -noappend -all-root -comp zstd -no-progress
out=dist/Scratch-$name.AppImage
cat "$tmp/runtime" "$tmp/fs" > "$out"
chmod +x "$out"
"$out" --appimage-version
