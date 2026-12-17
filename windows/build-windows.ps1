# Build the Plot Twist Windows package, in one run.
#
#   ./build-windows.ps1
#
# Run on a Windows machine or by the plot-twist-windows GitHub
# workflow (windows runners work, unlike the mac ones). Downloads the
# official QEMU Windows build, publishes the launcher, makes the
# amd64 guest disk and seed, and packages PlotTwist-Setup.exe with
# Inno Setup into windows/build/. Nothing is compiled from source
# except the small launcher.
$ErrorActionPreference = "Stop"
$PSNativeCommandUseErrorActionPreference = $true
Set-Location $PSScriptRoot
New-Item -ItemType Directory -Force build | Out-Null

# --- QEMU for Windows (official builds by Stefan Weil) -------------------
$qemuDir = "build/qemu"
if (-not (Test-Path "$qemuDir/qemu-system-x86_64w.exe")) {
    $index = Invoke-WebRequest "https://qemu.weilnetz.de/w64/" -UseBasicParsing
    $setup = ($index.Links | Where-Object { $_.href -match "^qemu-w64-setup-.*\.exe$" } |
        Select-Object -Last 1).href
    if (-not $setup) { throw "no QEMU windows build found at qemu.weilnetz.de" }
    Invoke-WebRequest "https://qemu.weilnetz.de/w64/$setup" -OutFile "build/qemu-setup.exe"
    # NSIS installer: silent install into build/qemu, then drop the uninstaller
    Start-Process "build/qemu-setup.exe" -ArgumentList "/S", "/D=$PWD\build\qemu" -Wait
    Remove-Item "build/qemu-setup.exe"
    Get-ChildItem "build/qemu" -Filter "unins*.exe" | Remove-Item -Force -ErrorAction SilentlyContinue
}

# --- Launcher ---------------------------------------------------------------
dotnet publish PlotTwist.csproj -c Release -r win-x64 --self-contained false -o build/app
Copy-Item build/app/PlotTwist.exe build/PlotTwist.exe -Force

# --- Guest disk (amd64) and seed ----------------------------------------------
$img = "ubuntu-26.04-server-cloudimg-amd64.img"
$base = "https://cloud-images.ubuntu.com/releases/26.04/release"
if (-not (Test-Path "build/$img")) {
    Invoke-WebRequest "$base/$img" -OutFile "build/$img"
}
Copy-Item "build/$img" build/PlotTwist.qcow2 -Force
& "build/qemu/qemu-img.exe" resize build/PlotTwist.qcow2 32G

pip install --quiet pycdlib
python make-seed.py

# --- Installer ------------------------------------------------------------------
$iscc = Get-Command ISCC.exe -ErrorAction SilentlyContinue
if (-not $iscc) {
    $iscc = Get-Item "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" -ErrorAction SilentlyContinue
}
if (-not $iscc) { throw "Inno Setup not found: install it from jrsoftware.org or use the GitHub workflow" }
& $iscc.Source package.iss
if (-not (Test-Path "build/PlotTwist-Setup.exe")) { throw "Inno Setup produced no build/PlotTwist-Setup.exe" }
Write-Host "done: windows/build/PlotTwist-Setup.exe"
