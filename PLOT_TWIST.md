# Plot Twist on UTM

One VM, no manager, one package. Download `Plot Twist OS.dmg` from the
"latest" release, drag the app to Applications, right-click it and
choose Open the first time because it is unsigned. That is the whole
install: no commands, no Homebrew, no VM settings, no stock UTM step.

First launch creates the VM itself and boots it. That first boot
installs Plot Twist inside the guest over the network, a few minutes,
and reboots into it. Later launches go straight in.

## How the package is made

Locally (the current route, since GitHub's mac runners never got
assigned to this repo's runs and cancelled them in queue three times
on 2026-12-17): clone the repo on an Apple silicon Mac and run
`./build-local.sh`. One command does the CI steps below on the Mac
itself and leaves `Plot Twist OS.dmg` in the repo folder.

`.github/workflows/plot-twist.yml`, on every push to main:

1. Builds the QEMU/SPICE sysroot for macOS arm64, cached after the
   first run. Upstream's full matrix in `build.yml` is manual-only in
   this fork.
2. Builds the app with `./scripts/build_utm.sh`.
3. Runs `guest/build-guest.sh` for the official Ubuntu arm64 cloud
   disk (about 0.6 GB, resized to 32 GB) and its cloud-init seed, and
   puts both in the app bundle's Resources.
4. Packages an unsigned DMG with `./scripts/package_mac.sh unsigned`
   and publishes it as the "latest" release, failing loudly if it
   ever reaches GitHub's 2 GiB per release asset limit.

The Windows package lives in `windows/` and is built by
`.github/workflows/plot-twist-windows.yml` on a real windows runner:
a small C# launcher (`Program.cs`) that boots QEMU fullscreen with
WHPX acceleration and no manager, the official QEMU Windows build
downloaded at package time, an amd64 guest disk from the same
`guest/user-data` seed, all wrapped by Inno Setup into
`PlotTwist-Setup.exe` and published to the same "latest" release as
the DMG. `./windows/build-windows.ps1` runs the same build by hand
on a Windows machine. Nothing there has compiled or booted yet
either; the first workflow run is its first test.

The guest is deliberately not first-booted in CI. GitHub's macOS
runners have no nested virtualization, so HVF cannot run there, and a
baked disk would be gigabytes bigger and risk that 2 GiB limit. The
raw disk fits and the real Mac does the installing once.

Nothing gigabytes-sized is in git.

## How it starts

- `Platform/macOS/UTMApp.swift` shows a black launch window instead of
  UTM's `ContentView`, then orders it out once the VM window is up. No
  library, no new/open VM menus, no menu bar extra, no server window.
- `startBundledPlotTwist()` in `Platform/macOS/UTMDataExtension.swift`
  boots the installed `Plot Twist.utm` if there is one. If not, it
  builds the whole configuration itself with UTM's own classes and
  the wizard's virtualised Linux defaults: aarch64 virt, hypervisor
  on, UEFI, `virtio-gpu-gl-pci`, virtio disk, the seed as a read-only
  CD, half the Mac's RAM between 4 and 8 GB, UTM's default core
  count. Saving copies the disk and seed out of the read-only app
  bundle into the app's own storage, so the user's disk persists and
  app updates never overwrite it.
- The seed CD is never removed. Same cloud-init instance-id, so it
  installs once and later boots ignore it.
- The VM display window shows no toolbar and no "Virtual Machine" menu
  (`VMDisplayWindowController.swift`).

## Signing

The DMG is unsigned, so Gatekeeper makes the first open a
right-click, Open. It also lacks USB and bridged networking. Shipping
properly needs a paid Apple Developer account, a Developer ID
certificate, three provisioning profiles (app, QEMUHelper,
QEMULauncher) with Apple's hypervisor entitlements
(`com.apple.vm.device-access`, `com.apple.vm.networking`, requested
from Apple and approved by them), then notarization.

The app is its own application, not UTM with a skin (renamed
2026-12-17): the macOS target's `PRODUCT_NAME` is "Plot Twist OS", its
bundle id is `us.totl.PlotTwistOS` (`PRODUCT_BUNDLE_PREFIX = us.totl`
in `Build.xcconfig`, default in both build scripts), the display
name is Plot Twist OS, and `package_mac.sh` packages Plot Twist OS.app
into Plot Twist OS.dmg. `PRODUCT_MODULE_NAME` stays UTM so the
generated `UTM-Swift.h` keeps its name. It installs beside a real UTM and uses its own
container and app group, so the two never touch each other's data.
Internal plumbing still says UTM in places users never see (the app
group suffix, the .utm file type, the scripting definition).

## Known gaps

- Nothing here has compiled or booted yet. It was written on a Linux
  box with no Mac or Xcode. The first CI run is the first compile and
  may well fail on something small, and the first boot on a real Mac
  is the first real test. The sysroot build is also the long pole in
  CI and the likeliest place for a runner to run out of disk or time;
  it is cached, so it only has to succeed once.
- Actions may need enabling once in the fork's Actions tab, because
  GitHub does not always run workflows in a fresh fork unasked.
- First launch copies the disk and then installs over the network
  with only a spinner and the guest console to show for it. It needs
  real progress.
- Closing the VM window leaves the app running with its launch window
  ordered out. Quit behaviour needs a decision: suspend and quit is
  the obvious one, and `AppDelegate` already saves state on quit.
- Settings is still UTM's settings. App icon is the TOTL logo for now (2026-12-19, `Platform/AppIcon.icon`).
- Guest updates happen inside the guest (`plot-twist-update`). The
  installed disk is never overwritten.
- ARM Linux gets Linux apps. It does not get Mac Steam or x86 games.
