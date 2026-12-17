#!/bin/bash
# Build the Plot Twist guest disk: official Ubuntu 24.04 arm64 cloud
# image + a cloud-init seed. Nothing is built from scratch and the
# gigabytes never go in git. Run on the Mac:
#
#   brew install qemu        # only for qemu-img, once
#   ./guest/build-guest.sh
#
# Output in guest/build/: PlotTwist.qcow2 and seed.iso.
# First boot does the installing (cloud-init, a few minutes, needs
# network), then reboots into Plot Twist. Later boots are direct.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
IMG=ubuntu-24.04-server-cloudimg-arm64.img
BASE=https://cloud-images.ubuntu.com/releases/24.04/release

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
rm -rf build/seed build/seed.iso
mkdir build/seed
cp user-data build/seed/user-data
cat > build/seed/meta-data << 'EOF'
instance-id: plot-twist-1
local-hostname: plot-twist
EOF
if command -v hdiutil >/dev/null; then
  hdiutil makehybrid -iso -joliet -default-volume-name cidata -o build/seed.iso build/seed >/dev/null
else
  genisoimage -output build/seed.iso -volid cidata -joliet -rock build/seed
fi

cat << 'EOF'

done: guest/build/PlotTwist.qcow2 + guest/build/seed.iso

in stock UTM, once:
  new vm, virtualize, linux, arm64, qemu backend
  display virtio-gpu-gl-pci, gpu acceleration on
  memory 8 gb or more, cpu cores default
  delete the default disk and installer, import PlotTwist.qcow2
  as the virtio disk, add seed.iso as a cd/dvd drive
  name it Plot Twist, boot it, wait for the first-boot install
  and its reboot, then shut down and remove seed.iso
the result is PlotTwist.utm, see ../PLOT_TWIST.md
EOF
