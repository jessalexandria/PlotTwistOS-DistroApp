# Plot Twist guest

The simplest reproducible guest: Canonical's official Ubuntu 24.04
arm64 cloud image, verified against its SHA256SUMS, plus one
cloud-init `user-data`. No bespoke distro, no ISO installer, no
gigabytes in git.

```bash
brew install qemu     # only for qemu-img, once
./guest/build-guest.sh
```

That makes `guest/build/PlotTwist.qcow2` (32 GB, `PLOT_TWIST_DISK`
to change) and `guest/build/seed.iso`. The script prints the stock
UTM settings: virtualize, Linux, ARM64, QEMU backend,
`virtio-gpu-gl-pci`, import the qcow2 as the virtio disk, seed.iso
as a CD for the first boot only, name it Plot Twist.

First boot installs everything over the network and reboots. Every
boot after that autologins on tty1 straight into the session. There
is no Ubuntu desktop, no display manager, no snap.

## Choices, and why

- **labwc, not cage.** Cage is a pure kiosk: one fullscreen app and
  nothing else can ever open. Native Linux apps have to open too, so
  the guest runs labwc, a small stacking Wayland compositor with
  Xwayland. Plot Twist autostarts fullscreen, other apps are normal
  windows, Super+Return is a terminal, Alt+Tab switches.
- **Electron arm64** comes from `npm install` inside the guest, so
  it is the real linux-arm64 Electron the Plot Twist repo pins, not
  a cross-build. It runs `--no-sandbox` because Ubuntu restricts
  unprivileged user namespaces and Electron's sandbox will not
  start, and `--ozone-platform=wayland` so it is not an Xwayland
  window. Node is NodeSource LTS because Ubuntu 24.04's node is too
  old.
- **Updates inside the guest**: `plot-twist-update` pulls
  PlotTwistOS and reinstalls. The app never overwrites an installed
  disk, so this is the only update path there is so far.
- Local user `plot`, console password `plot`, passwordless sudo, no
  ssh password auth. Fine for a test VM, change before shipping.

## Honest limits

- **Nothing here has booted.** It was written on a Linux box with no
  Mac, no UTM and no Apple silicon. The first real test is the first
  boot on the Mac, and the likely failures are small: a package
  name, Electron's Wayland flags, or labwc's config. Cloud-init
  logs are in `/var/log/cloud-init-output.log`, and tty2 is a plain
  login.
- **Plot Twist is a fullscreen Electron window**, so native windows
  can open but the shell does not know about them yet: no dock icons
  for Linux apps, no launching them from Plot Twist, and a
  fullscreen shell may sit over them until Alt+Tab. Real shell
  integration (the shell as a layer-shell surface, or the compositor
  reporting windows to it) is its own piece of work in PlotTwistOS,
  not here.
- **GPU is experimental upstream.** UTM's QEMU `virtio-gpu-gl-pci`
  gives OpenGL and Vulkan on Linux guests, but whether Chromium
  actually takes the accelerated path in this guest, and how the 3D
  xrOS scene performs, can only be seen on the Mac. Check
  `glxinfo -B` in the guest first. Dynamic resolution and clipboard
  under Wayland are also unproven here.
- ARM Linux gets Linux apps. It does not get Mac Steam, x86 games,
  or x86 Linux binaries without emulation, and none is set up.
- First boot needs network and takes minutes. A shipped image
  should be this disk after that first boot, with seed.iso removed,
  not the raw cloud image.
