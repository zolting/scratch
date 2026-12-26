#!/usr/bin/env bash
set -euo pipefail
apt=(sudo env DEBIAN_FRONTEND=noninteractive apt-get -o Acquire::Retries=3 -o Acquire::http::Timeout=20 -o Acquire::https::Timeout=20)
echo "::group::Install Ubuntu build and runtime packages"
"${apt[@]}" update
"${apt[@]}" install --no-install-recommends -y clang-19 libgtk-3-dev libwayland-dev libx11-dev libxkbcommon-dev libxcb1-dev libxcb-randr0-dev libfreetype-dev libharfbuzz-dev libfontconfig-dev libdbus-1-dev libvulkan-dev mesa-vulkan-drivers squashfs-tools xvfb xauth
echo "::endgroup::"
# The pinned Blood UI shader header uses C23 #embed.
echo "/usr/lib/llvm-19/bin" >> "$GITHUB_PATH"
arch=$(uname -m)
case "$arch" in
  aarch64)
    tool=arm64
    blood=d91624e00ac7560d213b17b6e0e44bd147710971a15a4fbd6985bf6efb506d7e
    gpu=015fcdf1dbae82e614a783cc38017e5399ae0927a889fe9b69c9b664bc61b47a ;;
  x86_64)
    tool=x86_64
    blood=22bc7b4896607dfc0d69dab91db54416b94367b81646e77d12054f682866ec9a
    gpu=95a4d90c071005a98d03eab348beaa6b07e16eb00d1dcdb9f8348f75eb97ec5a ;;
  *) exit 1 ;;
esac
echo "Installing Blood and wgpu-native for $arch"
cd "$RUNNER_TEMP"
curl -fsSL --connect-timeout 15 --max-time 90 --retry 3 --retry-max-time 180 "https://github.com/anomalyco/blood/releases/download/v0.0.23/blood-0.0.23-linux-$tool.tar.gz" -o blood.tar.gz
curl -fsSL --connect-timeout 15 --max-time 90 --retry 3 --retry-max-time 180 "https://github.com/gfx-rs/wgpu-native/releases/download/v29.0.1.1/wgpu-linux-$arch-release.zip" -o gpu.zip
echo "$blood  blood.tar.gz" | sha256sum -c -
echo "$gpu  gpu.zip" | sha256sum -c -
mkdir blood-toolchain
tar -xf blood.tar.gz -C blood-toolchain
echo "$RUNNER_TEMP/blood-toolchain" >> "$GITHUB_PATH"
unzip -qo gpu.zip
sudo cp -r include/webgpu /usr/local/include/
sudo cp lib/libwgpu_native.so /usr/local/lib/
sudo ldconfig
