//
// Copyright © 2020 osy. All rights reserved.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
//

import Foundation
import Carbon.HIToolbox

extension UTMData {
    func run(vm: VMData, options: UTMVirtualMachineStartOptions = [], startImmediately: Bool = true) {
        var window: Any? = vmWindows[vm]
        if window == nil {
            let close = {
                self.vmWindows.removeValue(forKey: vm)
                window = nil
            }
            if let avm = vm.wrapped as? UTMAppleVirtualMachine {
                if avm.config.system.architecture == UTMAppleConfigurationSystem.currentArchitecture {
                    let primarySerialIndex = avm.config.serials.firstIndex { $0.mode == .builtin }
                    if let primarySerialIndex = primarySerialIndex {
                        window = VMDisplayAppleTerminalWindowController(primaryForIndex: primarySerialIndex, vm: avm, onClose: close)
                    }
                    if !avm.config.displays.isEmpty {
                        window = VMDisplayAppleDisplayWindowController(vm: avm, onClose: close)
                    } else if avm.config.displays.isEmpty && window == nil {
                        window = VMHeadlessSessionState(for: avm, onStop: close)
                    }
                }
            }
            if let qvm = vm.wrapped as? UTMQemuVirtualMachine {
                if !qvm.config.displays.isEmpty {
                    window = VMDisplayQemuMetalWindowController(vm: qvm, onClose: close)
                } else if !qvm.config.serials.filter({ $0.mode == .builtin }).isEmpty {
                    window = VMDisplayQemuTerminalWindowController(vm: qvm, onClose: close)
                } else {
                    window = VMHeadlessSessionState(for: qvm, onStop: close)
                }
            }
            if window == nil {
                DispatchQueue.main.async {
                    self.alertItem = .message(NSLocalizedString("This virtual machine cannot be run on this machine.", comment: "UTMDataExtension"))
                }
            }
        }
        if let unwrappedWindow = window as? VMDisplayWindowController {
            vmWindows[vm] = unwrappedWindow
            vm.wrapped!.delegate = unwrappedWindow
            unwrappedWindow.showWindow(nil)
            // a hidden app's window is not visible and making it main throws
            if unwrappedWindow.window!.canBecomeMain {
                unwrappedWindow.window!.makeMain()
            }
            if startImmediately {
                unwrappedWindow.requestAutoStart(options: options)
            }
        } else if let unwrappedWindow = window as? VMHeadlessSessionState {
            vmWindows[vm] = unwrappedWindow
            if startImmediately {
                if vm.wrapped!.state == .paused {
                    vm.wrapped!.requestVmResume()
                } else if vm.wrapped!.state == .stopped {
                    vm.wrapped!.requestVmStart(options: options)
                }
            }
        } else {
            logger.critical("Failed to create window controller.")
        }
    }
    
    /// Start a remote session and return SPICE server port.
    /// - Parameters:
    ///   - vm: VM to start
    ///   - options: Start options
    ///   - server: Remote server
    /// - Returns: Port number to SPICE server
    func startRemote(vm: VMData, options: UTMVirtualMachineStartOptions, forClient client: UTMRemoteServer.Remote) async throws -> UTMRemoteMessageServer.StartVirtualMachine.ServerInformation {
        guard let wrapped = vm.wrapped as? UTMQemuVirtualMachine, type(of: wrapped).capabilities.supportsRemoteSession else {
            throw UTMDataError.unsupportedBackend
        }
        if let existingSession = vmWindows[vm] as? VMRemoteSessionState, let spiceServerInfo = wrapped.spiceServerInfo {
            if wrapped.state == .paused {
                try await wrapped.resume()
            }
            existingSession.client = client
            return spiceServerInfo
        }
        guard vmWindows[vm] == nil else {
            throw UTMDataError.virtualMachineUnavailable
        }
        let session = VMRemoteSessionState(for: wrapped, client: client) {
            self.vmWindows.removeValue(forKey: vm)
        }
        try await wrapped.start(options: options.union(.remoteSession))
        vmWindows[vm] = session
        guard let spiceServerInfo = wrapped.spiceServerInfo else {
            throw UTMDataError.unsupportedBackend
        }
        return spiceServerInfo
    }

    func stop(vm: VMData) {
        guard let wrapped = vm.wrapped else {
            return
        }
        Task {
            if wrapped.registryEntry.isSuspended && !wrapped.isRunningAsDisposible {
                try? await wrapped.deleteSnapshot(name: nil)
            }
            if vm.state == .started || vm.state == .paused {
                try? await wrapped.stop(usingMethod: .force)
            } else {
                try? await wrapped.stop(usingMethod: .kill)
            }
            await MainActor.run {
                self.close(vm: vm)
            }
        }
    }
    
    func close(vm: VMData) {
        if let window = vmWindows.removeValue(forKey: vm) as? VMDisplayWindowController {
            DispatchQueue.main.async {
                window.close()
            }
        }
    }

    /// Plot Twist is the app, not a VM the user picks from a library.
    /// The package carries the raw Ubuntu cloud disk and its cloud-init
    /// seed in the app bundle; the first launch builds the whole VM
    /// configuration itself, with UTM's own classes and the same defaults
    /// the wizard's virtualised Linux path uses, and boots it. That first
    /// boot installs Plot Twist over the network and reboots into it.
    /// Every launch after that boots the installed copy, so the user's
    /// disk persists and app updates do not overwrite it. Nobody ever
    /// picks a setting.
    /// This build carries no vmnet entitlement, so Shared, Host Only
    /// and Bridged networking refuse to start. Emulated VLAN is the
    /// mode that needs no entitlement, and it is the only mode this
    /// app ever uses: the wizard default on macOS is Shared, so the
    /// bundled VM has to be corrected explicitly, on first creation
    /// and on every launch of an already created one.
    private func forceEmulatedNetwork(_ config: UTMQemuConfiguration) {
        for i in config.networks.indices {
            config.networks[i].mode = .emulated
        }
    }

    /// The cloud-init seed must not ride as a CD: on a virt machine the
    /// wizard default for a CD is USB storage, which enumerates
    /// asynchronously and can still be missing when cloud-init's
    /// ds-identify runs at the start of boot. The guest then finds no
    /// datasource, never creates the plot user and stops at a stock
    /// Ubuntu login that nothing can log into. As a read-only virtio
    /// disk the seed is on the PCI bus with the main disk, present
    /// from the first moment, and cloud-init finds it by its cidata
    /// label regardless of device type. Corrected on every launch so
    /// a VM created before this gets repaired in place.
    private func forceSeedDrive(_ config: UTMQemuConfiguration) {
        for i in config.drives.indices
        where config.drives[i].imageName?.contains("seed") == true {
            config.drives[i].imageType = .disk
            config.drives[i].interface = .virtio
            config.drives[i].isReadOnly = true
        }
    }

    func startBundledPlotTwist() async throws {
        await listRefresh()
        let installed = Self.defaultStorageUrl.appendingPathComponent("Plot Twist.utm", isDirectory: true)
        if let vm = virtualMachines.first(where: { isSameFile($0.pathUrl, as: installed) }), vm.wrapped != nil {
            var rebuild = false
            if let qemuConfig = vm.wrapped?.config as? UTMQemuConfiguration {
                // a VM created while the seed still rode as a CD never
                // saw a datasource: the guest booted once, cloud-init
                // found nothing, and its disk holds a stock ubuntu no
                // password can log into. it never installed, so it
                // holds nothing worth keeping. delete it and let the
                // fresh path below build a new one instead of booting
                // the dead guest again
                rebuild = qemuConfig.drives.contains(where: {
                    $0.imageName?.contains("seed") == true && $0.imageType != .disk
                })
                if !rebuild {
                    // the name is the window title: a VM saved by an
                    // older build still carries the old one
                    qemuConfig.information.name = "PlotTwistOS"
                    forceEmulatedNetwork(qemuConfig)
                    forceSeedDrive(qemuConfig)
                    try? await qemuConfig.save(to: vm.pathUrl)
                }
            }
            if !rebuild {
                run(vm: vm)
                return
            }
            try? await delete(vm: vm)
            await listRefresh()
        }
        let fileManager = FileManager.default
        guard let resources = Bundle.main.resourceURL else {
            throw "Plot Twist guest is not in this build yet."
        }
        let disk = resources.appendingPathComponent("PlotTwist.qcow2")
        let seed = resources.appendingPathComponent("plot-twist-seed.iso")
        guard fileManager.fileExists(atPath: disk.path), fileManager.fileExists(atPath: seed.path) else {
            throw "Plot Twist guest is not in this build yet."
        }
        try fileManager.createDirectory(at: Self.defaultStorageUrl, withIntermediateDirectories: true)

        let architecture = QEMUArchitecture.aarch64
        let target = architecture.targetType.default
        let config = UTMQemuConfiguration()
        config.information.name = "PlotTwistOS"
        config.system.architecture = architecture
        config.system.target = target
        config.reset(forArchitecture: architecture, target: target)
        // half the Mac, between 4 and 8 GB
        let halfMib = Int(ProcessInfo.processInfo.physicalMemory / 2 / 1048576)
        config.system.memorySize = min(8192, max(4096, halfMib))
        config.system.cpuCount = 0 // UTM's default for the host
        config.qemu.hasHypervisor = true
        forceEmulatedNetwork(config)
        if config.sharing.directoryShareMode != .none {
            config.sharing.directoryShareMode = .virtfs
        }
        // Plot Twist is 3D, so the GL card, exactly as the wizard picks it
        if config.displays.first != nil,
           architecture.displayDeviceType.allRawValues.contains(where: { $0 == "virtio-gpu-gl-pci" }) {
            config.displays[0].hardware = AnyQEMUConstant(rawValue: "virtio-gpu-gl-pci")!
        }
        var mainDrive = UTMQemuConfigurationDrive(forArchitecture: architecture, target: target)
        mainDrive.imageURL = disk
        mainDrive.imageType = .disk
        mainDrive.interface = UTMQemuConfigurationDrive.defaultInterface(forArchitecture: architecture, target: target, imageType: .disk)
        config.drives.append(mainDrive)
        // the cloud-init seed rides inside the VM as a read-only virtio
        // disk, never a CD (see forceSeedDrive). It is never removed:
        // same instance-id, so cloud-init installs once and later
        // boots ignore it
        var seedDrive = UTMQemuConfigurationDrive(forArchitecture: architecture, target: target)
        seedDrive.imageURL = seed
        seedDrive.imageType = .disk
        seedDrive.interface = .virtio
        seedDrive.isReadOnly = true
        seedDrive.isRawImage = true
        config.drives.append(seedDrive)

        // saving copies the disk and seed into the VM's own storage; a
        // signed app bundle is read-only and a VM disk is not
        let vm = try await create(config: config)
        guard vm.wrapped != nil else {
            throw "Plot Twist could not be created."
        }
        run(vm: vm)
    }
}
