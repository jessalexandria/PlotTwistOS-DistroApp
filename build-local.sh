#!/bin/bash
# Build the whole Plot Twist package on this Mac, in one command.
#
#   ./build-local.sh
#
# Does exactly what .github/workflows/plot-twist.yml does in CI:
# installs the build tools, builds the QEMU sysroot (slow the first
# time, reused after that), builds the app, makes the guest disk and
# seed, and packages an unsigned PlotTwist.dmg in this folder.
# Nothing to configure. Apple silicon and a full Xcode install only.
set -euo pipefail
cd "$(dirname "$0")"

say() { printf '\n==> %s\n' "$*"; }

# --- machine checks ---------------------------------------------------
[ "$(uname -m)" = "arm64" ] || { echo "apple silicon only"; exit 1; }
[ -d /Applications/Xcode.app ] || { echo "install Xcode from the App Store first, open it once, then rerun"; exit 1; }
if [ "$(xcode-select -p)" != "/Applications/Xcode.app/Contents/Developer" ]; then
  say "pointing xcode-select at Xcode (asks for your password once)"
  sudo xcode-select -s /Applications/Xcode.app
fi
command -v brew >/dev/null || { echo "install Homebrew first: https://brew.sh"; exit 1; }
eval "$(/opt/homebrew/bin/brew shellenv)"

# --- build tools (same list as CI) ------------------------------------
say "build tools"
brew list bison >/dev/null 2>&1 || brew install bison pkg-config gettext glib-utils libgpg-error nasm make meson cmake
brew list llvm >/dev/null 2>&1 || brew install llvm spirv-llvm-translator libxcb libxrandr
brew list qemu >/dev/null 2>&1 || brew install qemu
export PATH="/opt/homebrew/opt/bison/bin:$PATH"
pip3 install --break-system-packages --user six pyparsing pyyaml setuptools distlib mako 2>/dev/null || \
  pip3 install --user six pyparsing pyyaml setuptools distlib mako
gem list -i xcpretty >/dev/null 2>&1 || gem install --user-install xcpretty

# --- sysroot (the long pole, built once) -------------------------------
if [ -d sysroot-macos-arm64 ]; then
  say "sysroot already built, skipping"
else
  say "building QEMU sysroot, this is the slow one (30 to 90 minutes first time)"
  ./scripts/build_dependencies.sh -p macos -a arm64
fi

# --- app ---------------------------------------------------------------
say "building the app"
./scripts/build_utm.sh -k macosx -s macOS -a arm64 -o UTM

# --- guest disk and seed, inside the app -------------------------------
say "guest disk"
./guest/build-guest.sh
RES="UTM.xcarchive/Products/Applications/UTM.app/Contents/Resources"
cp guest/build/PlotTwist.qcow2 guest/build/plot-twist-seed.iso "$RES/"

# --- package ------------------------------------------------------------
say "packaging PlotTwist.dmg"
./scripts/package_mac.sh unsigned UTM.xcarchive .
mv -f UTM.dmg PlotTwist.dmg
ls -lh PlotTwist.dmg
say "done: open PlotTwist.dmg, drag the app to Applications, right-click it and choose Open the first time"
