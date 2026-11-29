#!/usr/bin/env bash
set -euo pipefail

NDK_VERSION="28.2.13676358"
CMAKE_VERSION="3.22.1"
SDK_ROOT="${ANDROID_HOME:-/opt/android-sdk}"

# Ensure ~/.bashrc works in non-interactive shells and exports required paths
sed -i '/case \$- in/,/esac/d' "$HOME/.bashrc" 2>/dev/null || true
grep -qxF 'export PATH="$HOME/.pub-cache/bin:$HOME/.local/bin:$PATH"' "$HOME/.bashrc" \
  || echo 'export PATH="$HOME/.pub-cache/bin:$HOME/.local/bin:$PATH"' >> "$HOME/.bashrc"
grep -qxF "export ANDROID_NDK_HOME=\"$SDK_ROOT/ndk/$NDK_VERSION\"" "$HOME/.bashrc" \
  || echo "export ANDROID_NDK_HOME=\"$SDK_ROOT/ndk/$NDK_VERSION\"" >> "$HOME/.bashrc"

export PATH="$HOME/.pub-cache/bin:$HOME/.local/bin:$PATH"
export ANDROID_NDK_HOME="$SDK_ROOT/ndk/$NDK_VERSION"

mkdir -p "$HOME/.local/bin"

# Linux desktop Flutter dependencies (fixes flutter doctor Linux toolchain check)
if ! dpkg -s libgtk-3-dev mesa-utils >/dev/null 2>&1; then
  sudo DEBIAN_FRONTEND=noninteractive apt-get update -qq
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    libgtk-3-dev mesa-utils
fi

# Android NDK & CMake for native C/C++ builds (e.g., audio/voice codecs)
if [ ! -d "$SDK_ROOT/ndk/$NDK_VERSION" ] || [ ! -d "$SDK_ROOT/cmake/$CMAKE_VERSION" ]; then
  yes | sdkmanager --licenses >/dev/null 2>&1 || true
  sdkmanager --install "ndk;$NDK_VERSION" "cmake;$CMAKE_VERSION"
fi

# Cloud / backend CLIs installed under $HOME/.local so they persist across VM wakes
if ! command -v firebase >/dev/null 2>&1 || ! command -v supabase >/dev/null 2>&1; then
  npm install -g --prefix "$HOME/.local" --no-audit --no-fund firebase-tools supabase
fi

# FlutterFire CLI
if ! command -v flutterfire >/dev/null 2>&1; then
  dart pub global activate flutterfire_cli
fi

# Install Flutter/Dart dependencies once a pubspec.yaml exists in the repository
if [ -f pubspec.yaml ]; then
  flutter pub get
fi
