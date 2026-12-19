# PlotTwistOS

One VM, no manager, one package per platform. First launch creates
the VM itself and installs Plot Twist inside it over the network, a
few minutes, then reboots into it. No settings, no commands.

## Installing on a Mac

1. Download `PlotTwistOS.dmg` from the "latest" release.
2. Open it and drag the app to Applications.
3. Right-click the app and choose Open the first time (it is
   unsigned), then open it normally after that.

Apple silicon only.

## Installing on Windows

1. Download `PlotTwist-Setup.exe` from the "latest" release.
2. Run it and finish the installer.
3. Open Plot Twist from the Start menu or the desktop shortcut.

x86-64 only. If launches are slow, turn on "Windows Hypervisor
Platform" in Windows Features and reboot once; the app still runs
without it, just emulated.
