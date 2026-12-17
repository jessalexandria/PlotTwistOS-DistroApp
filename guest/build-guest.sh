#!/bin/bash
# Build the Plot Twist guest disk: official Ubuntu 26.04 arm64 cloud
# image + a cloud-init seed. Nothing is built from scratch and the
# gigabytes never go in git. CI runs this (.github/workflows/
# plot-twist.yml) and puts the output in the app bundle; nobody
# runs it by hand. It needs qemu-img, for the resize only.
#
# Output in guest/build/: PlotTwist.qcow2 and plot-twist-seed.iso.
# First boot does the installing (cloud-init, a few minutes, needs
# network), then reboots into Plot Twist. Later boots are direct.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
ARCH="${GUEST_ARCH:-arm64}"
IMG=ubuntu-26.04-server-cloudimg-$ARCH.img
BASE=https://cloud-images.ubuntu.com/releases/26.04/release

command -v qemu-img >/dev/null || { echo "qemu-img missing: brew install qemu"; exit 1; }

if [ ! -f "build/$IMG" ]; then
  curl -L --fail -o "build/$IMG.partial" "$BASE/$IMG"
  mv "build/$IMG.partial" "build/$IMG"
fi
curl -L --fail -s -o build/SHA256SUMS "$BASE/SHA256SUMS"
( cd build && grep " \*$IMG\$" SHA256SUMS | shasum -a 256 -c - )

# a fresh disk every run, so a half-installed guest is never reused
cp "build/$IMG" build/PlotTwist.qcow2
qemu-img resize build/PlotTwist.qcow2 "${PLOT_TWIST_DISK:-32G}"

# NoCloud seed: an ISO labelled cidata holding user-data + meta-data
rm -rf build/seed build/plot-twist-seed.iso
mkdir build/seed
cp user-data build/seed/user-data
cat > build/seed/meta-data << 'EOF'
instance-id: plot-twist-1
local-hostname: plot-twist
EOF
if command -v hdiutil >/dev/null; then
  hdiutil makehybrid -iso -joliet -default-volume-name cidata -o build/plot-twist-seed.iso build/seed >/dev/null
else
  genisoimage -output build/plot-twist-seed.iso -volid cidata -joliet -rock build/seed
fi

echo "done: guest/build/PlotTwist.qcow2 + guest/build/plot-twist-seed.iso"
