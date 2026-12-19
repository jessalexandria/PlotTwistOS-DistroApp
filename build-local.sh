#!/bin/bash
# Build the whole Plot Twist package on this Mac, in one command.
#
#   ./build-local.sh
#
# The script installs everything it needs itself: Homebrew, the
# command line tools, Xcode (via xcodes, asks for your Apple ID
# once), a GitHub login for one download, and the small tools.
# The QEMU sysroot is NOT compiled: upstream UTM publishes a prebuilt
# one as a CI artifact, this downloads it (about 350 MB), which is
# what keeps the whole build in the 5 to 10 minute range. Only if
# that download ever fails does it fall back to building the sysroot
# from source, which is slow.
#
# Ends with Plot Twist OS.dmg in this folder. Apple silicon only.
set -euo pipefail
cd "$(dirname "$0")"

say() { printf '\n==> %s\n' "$*"; }

[ "$(uname -m)" = "arm64" ] || { echo "apple silicon only"; exit 1; }

# --- Homebrew ------------------------------------------------------------
if ! command -v brew >/dev/null; then
  say "installing Homebrew (asks for your mac password once)"
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi
eval "$(/opt/homebrew/bin/brew shellenv)"

# --- Xcode ----------------------------------------------------------------
if [ ! -d /Applications/Xcode.app ]; then
  say "installing Xcode (asks for your Apple ID once, big download)"
  brew list xcodes >/dev/null 2>&1 || brew install xcodesorg/made/xcodes aria2
  xcodes install --latest --experimental-unxip
fi
if [ "$(xcode-select -p)" != "/Applications/Xcode.app/Contents/Developer" ]; then
  sudo xcode-select -s /Applications/Xcode.app
fi
sudo xcodebuild -license accept 2>/dev/null || true
sudo xcodebuild -runFirstLaunch >/dev/null 2>&1 || true
# Newer Xcode ships the Metal shader compiler as a separate component.
# Without it the build dies at CompileMetalFile CSShaders.metal on a
# fresh machine, so fetch it here. No-op where it is already present
# or the Xcode is too old to have components.
xcodebuild -downloadComponent MetalToolchain >/dev/null 2>&1 || true

# --- small tools ------------------------------------------------------------
say "tools"
brew list gh >/dev/null 2>&1 || brew install gh
brew list qemu >/dev/null 2>&1 || brew install qemu
gem list -i xcpretty >/dev/null 2>&1 || gem install --user-install xcpretty

# --- sysroot: download prebuilt, never compile unless forced -----------------
if [ -d sysroot-macOS-arm64 ]; then
  say "sysroot already here, skipping"
else
  gh auth status >/dev/null 2>&1 || { say "one GitHub login, needed once to fetch the prebuilt sysroot"; gh auth login; }
  say "downloading prebuilt sysroot from upstream UTM"
  if ART_ID=$(gh api "repos/utmapp/UTM/actions/artifacts?name=Sysroot-macos-arm64&per_page=5" \
      --jq '[.artifacts[] | select(.expired == false)][0].id' 2>/dev/null) && [ -n "$ART_ID" ] && [ "$ART_ID" != "null" ]; then
    gh api "repos/utmapp/UTM/actions/artifacts/$ART_ID/zip" > /tmp/sysroot-artifact.zip
    rm -rf /tmp/sysroot-artifact && mkdir /tmp/sysroot-artifact
    unzip -q /tmp/sysroot-artifact.zip -d /tmp/sysroot-artifact
    tar -xzf /tmp/sysroot-artifact/sysroot.tgz
    rm -rf /tmp/sysroot-artifact /tmp/sysroot-artifact.zip
    # The project looks for sysroot-macOS-arm64 (capital OS, that is
    # what build_dependencies.sh creates) but the artifact names it
    # lowercase. On a case-sensitive volume those are two different
    # folders and every sysroot header goes missing, so force the
    # exact name here.
    if [ -d sysroot-macos-arm64 ] && [ ! -d sysroot-macOS-arm64 ]; then
      mv sysroot-macos-arm64 sysroot-macOS-arm64
    fi
  else
    echo "prebuilt sysroot download failed, building from source (slow, 30 to 90 minutes)"
    brew install bison pkg-config gettext glib-utils libgpg-error nasm make meson cmake llvm spirv-llvm-translator libxcb libxrandr
    export PATH="/opt/homebrew/opt/bison/bin:$PATH"
    pip3 install --break-system-packages --user six pyparsing pyyaml setuptools distlib mako 2>/dev/null || \
      pip3 install --user six pyparsing pyyaml setuptools distlib mako
    ./scripts/build_dependencies.sh -p macos -a arm64
  fi
fi

# --- app ---------------------------------------------------------------------
say "building the app"
./scripts/build_utm.sh -k macosx -s macOS -a arm64 -o UTM

# --- guest disk and seed, inside the app --------------------------------------
say "guest disk"
./guest/build-guest.sh
RES="UTM.xcarchive/Products/Applications/Plot Twist OS.app/Contents/Resources"
cp guest/build/PlotTwist.qcow2 guest/build/plot-twist-seed.iso "$RES/"

# --- package -------------------------------------------------------------------
say "packaging Plot Twist OS.dmg"
./scripts/package_mac.sh unsigned UTM.xcarchive .
ls -lh "Plot Twist OS.dmg"
say "done: open Plot Twist OS.dmg, drag the app to Applications, right-click it and choose Open the first time"
