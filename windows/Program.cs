// Plot Twist launcher for Windows.
//
// One job: boot the bundled Plot Twist VM in QEMU, fullscreen, with
// no QEMU menus or manager anywhere. First run copies the guest disk
// out of the install folder into %LOCALAPPDATA%\PlotTwist so it
// persists and app updates never overwrite it. Later runs boot the
// copy. The seed CD stays attached, same as the Mac version: same
// cloud-init instance-id, so it installs once and later boots ignore
// it.
//
// Acceleration is WHPX (Windows Hypervisor Platform). If that is not
// enabled the first launch falls back to plain emulation so the user
// still gets in, slowly, instead of an error.

using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

internal static class Program
{
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GlobalMemoryStatusEx(ref MemoryStatusEx lpBuffer);

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Auto)]
    private struct MemoryStatusEx
    {
        public uint dwLength;
        public uint dwMemoryLoad;
        public ulong ullTotalPhys;
        public ulong ullAvailPhys;
        public ulong ullTotalPageFile;
        public ulong ullAvailPageFile;
        public ulong ullTotalVirtual;
        public ulong ullAvailVirtual;
        public ulong ullAvailExtendedVirtual;
    }

    [STAThread]
    private static void Main()
    {
        string installDir = AppDomain.CurrentDomain.BaseDirectory;
        string dataDir = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "PlotTwist");
        Directory.CreateDirectory(dataDir);

        string disk = Path.Combine(dataDir, "PlotTwist.qcow2");
        string seed = Path.Combine(dataDir, "plot-twist-seed.iso");
        if (!File.Exists(disk))
        {
            File.Copy(Path.Combine(installDir, "PlotTwist.qcow2"), disk);
            File.Copy(Path.Combine(installDir, "plot-twist-seed.iso"), seed);
        }

        string qemu = Path.Combine(installDir, "qemu", "qemu-system-x86_64w.exe");
        if (!File.Exists(qemu))
        {
            MessageBox.Show("QEMU is missing from the install folder. Reinstall Plot Twist.",
                "Plot Twist", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return;
        }

        if (!TryLaunch(qemu, installDir, disk, seed, "whpx"))
        {
            TryLaunch(qemu, installDir, disk, seed, "tcg");
        }
    }

    private static bool TryLaunch(string qemu, string installDir, string disk, string seed, string accel)
    {
        long ramMb = 4096;
        var status = new MemoryStatusEx { dwLength = (uint)Marshal.SizeOf(typeof(MemoryStatusEx)) };
        if (GlobalMemoryStatusEx(ref status))
        {
            long half = (long)(status.ullTotalPhys / (1024 * 1024) / 2);
            ramMb = Math.Max(4096, Math.Min(8192, half));
        }
        int cores = Math.Max(2, Environment.ProcessorCount / 2);

        string args = string.Join(" ", new[]
        {
            "-name \"Plot Twist\"",
            "-machine q35,accel=" + accel,
            accel == "whpx" ? "-cpu host" : "-cpu max",
            "-m " + ramMb,
            "-smp " + cores,
            "-drive file=\"" + disk + "\",if=virtio,format=qcow2",
            "-drive file=\"" + seed + "\",media=cdrom,readonly=on",
            "-device virtio-gpu-pci",
            "-device qemu-xhci -device usb-tablet",
            "-netdev user,id=net0 -device virtio-net-pci,netdev=net0",
            "-audiodev dsound,id=audio0 -device intel-hda -device hda-duplex,audiodev=audio0",
            "-display gtk,show-cursor=on",
            "-full-screen",
        });

        string firmware = Path.Combine(installDir, "qemu", "share", "edk2-x86_64-code.fd");
        if (File.Exists(firmware))
        {
            args += " -bios \"" + firmware + "\"";
        }

        var proc = new Process
        {
            StartInfo = new ProcessStartInfo
            {
                FileName = qemu,
                Arguments = args,
                WorkingDirectory = Path.Combine(installDir, "qemu"),
                UseShellExecute = false,
            },
        };
        try
        {
            proc.Start();
        }
        catch
        {
            return false;
        }

        // WHPX unavailable makes QEMU die almost immediately. Give it a
        // moment, and only call it a failure if it already exited badly.
        Thread.Sleep(2500);
        if (proc.HasExited && proc.ExitCode != 0)
        {
            return false;
        }
        proc.WaitForExit();
        return true;
    }
}
