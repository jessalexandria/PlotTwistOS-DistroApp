; Plot Twist for Windows installer (Inno Setup).
; Built by build-windows.ps1. Everything the app needs is inside:
; the launcher, QEMU, the guest disk and the seed. The user installs
; this one file and runs Plot Twist. No commands, no settings.

[Setup]
AppName=Plot Twist OS
AppVersion=1.0
DefaultDirName={autopf}\PlotTwist
DefaultGroupName=Plot Twist OS
DisableProgramGroupPage=yes
OutputBaseFilename=PlotTwist-Setup
OutputDir=build
Compression=lzma2
SolidCompression=yes
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=admin

[Files]
Source: "build\PlotTwist.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "build\qemu\*"; DestDir: "{app}\qemu"; Flags: ignoreversion recursesubdirs
Source: "build\PlotTwist.qcow2"; DestDir: "{app}"; Flags: ignoreversion
Source: "build\plot-twist-seed.iso"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\Plot Twist OS"; Filename: "{app}\PlotTwist.exe"
Name: "{autodesktop}\Plot Twist OS"; Filename: "{app}\PlotTwist.exe"; Tasks: desktopicon

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Shortcuts:"
