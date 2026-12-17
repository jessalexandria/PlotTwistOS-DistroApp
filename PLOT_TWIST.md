# Plot Twist on UTM

One VM, no manager. The macOS app boots `PlotTwist.utm` and shows nothing
else: no library, no new/open VM menus, no menu bar extra, no server window.

## How it starts

- `Platform/macOS/UTMApp.swift` shows a black launch window instead of
  UTM's `ContentView`, then orders it out once the VM window is up.
- `startBundledPlotTwist()` in `Platform/macOS/UTMDataExtension.swift`
  copies `Contents/Resources/PlotTwist.utm` into the app's own storage on
  first launch (a signed bundle is read-only, a VM disk is not), through a
  `.partial` name so an interrupted copy is never mistaken for the VM.
  Later launches boot the installed copy, so the user's disk persists and
  app updates do not overwrite it.
- A `PlotTwist.utm` already in storage wins. That is the test path before
  any image is bundled: put one in the app sandbox Documents folder.
- The VM display window shows no toolbar and no "Virtual Machine" menu
  (`VMDisplayWindowController.swift`). The toolbar items and menu items
  stay wired up underneath because `setControl()` updates them; they are
  just never shown.

## The image (not in this repo, not invented here)

Build it with `guest/build-guest.sh` (official Ubuntu arm64 cloud
image plus cloud-init, see `guest/README.md`), boot it once in stock
UTM on the Mac, and keep the result:

- Virtualize, Linux, ARM64, QEMU backend (not Apple Virtualization:
  its Linux graphics are 2D and Plot Twist is 3D), `virtio-gpu-gl-pci`.
- Minimal ARM Ubuntu, no Ubuntu desktop, autologin straight into
  labwc running Plot Twist (not cage: native apps have to open too).
- Name the VM "Plot Twist" (that is the display window title) and the
  bundle `PlotTwist.utm`. Remove the installer ISO drive before shipping.
- It is gigabytes, so it does not go in git. It gets copied into
  `Contents/Resources/` at package time, after the archive is built and
  before signing, or added in Xcode as a folder reference.

## Building

UTM cannot build from a bare clone. It needs the prebuilt QEMU/SPICE
`Sysroot-macos-arm64` artifact from UTM's GitHub Actions at the repo root,
the latest Xcode, then `./scripts/build_utm.sh` and
`./scripts/package_mac.sh` (see `Documentation/MacDevelopment.md`).

Unsigned is enough to test on one Mac. It lacks USB and bridged networking.
Shipping to anyone else needs a paid Apple Developer account, a Developer
ID certificate, three provisioning profiles (app, QEMUHelper, QEMULauncher)
with Apple's hypervisor entitlements (`com.apple.vm.device-access`,
`com.apple.vm.networking`, requested from Apple and approved by them),
then notarization. Bundle IDs also have to stop being `com.utmapp.*` first,
via `PRODUCT_BUNDLE_PREFIX` in `CodeSigning.xcconfig`.

`PRODUCT_NAME` is still UTM on purpose: `scripts/package_mac.sh` hard-codes
`UTM.app` and the `UTM` executable. Only the display name is Plot Twist so
far. Rename the product and the packaging script together, later.

## Known gaps

- Nothing here has been compiled. There is no Mac or Xcode on the machine
  this was written on.
- Closing the VM window leaves the app running with its launch window
  ordered out. Quit behaviour needs a decision: suspend and quit is the
  obvious one, and `AppDelegate` already saves state on quit.
- First launch copies gigabytes with only a spinner. It needs progress,
  and the disk space question answered before it starts.
- Settings is still UTM's settings. App icon is still UTM's.
- No update path for the guest image yet. The installed copy is never
  overwritten, so guest updates have to happen inside the guest.
