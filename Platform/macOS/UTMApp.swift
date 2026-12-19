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

import SwiftUI
import AppKit
import AppIntents

struct UTMApp: App {
    let data: UTMData
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate: AppDelegate

    init() {
        let data = UTMData()
        self.data = data
        if #available(macOS 13, *) {
            AppDependencyManager.shared.add(dependency: data)
        }
        // set here rather than when the home window appears: AppleScript (and utmctl)
        // must see the VMs even if UTM is relaunched hidden with its window closed
        appDelegate.data = data
    }

    @ViewBuilder
    var homeWindow: some View {
        PlotTwistLaunchView().environmentObject(data)
            .onReceive(.vmSessionError) { notification in
                if let message = notification.userInfo?["Message"] as? String {
                    data.showErrorAlert(message: message)
                }
            }  
    }
    
    @SceneBuilder
    var oldBody: some Scene {
        WindowGroup {
            homeWindow
        }
        Settings {
            SettingsView()
        }
    }
    
    @available(macOS 13, *)
    @SceneBuilder
    var newBody: some Scene {
        Window("PlotTwistOS", id: "home") {
            homeWindow
                .navigationTitle("PlotTwistOS")
        }
        Settings {
            SettingsView()
        }
    }
    
    // HACK: SwiftUI doesn't provide if-statement support in SceneBuilder
    var body: some Scene {
        if #available(macOS 13, *) {
            return newBody
        } else {
            return oldBody
        }
    }
    
}

/// The only window Plot Twist owns itself: black while the bundled VM is
/// copied (first launch) and booted, then out of the way. There is no VM
/// library to show, and the VM display window is the app from here on.
/// It is ordered out rather than closed, because closing the last SwiftUI
/// window while the VM is still starting can quit the app under it.
private struct PlotTwistLaunchView: View {
    @EnvironmentObject private var data: UTMData
    @State private var status = "Starting Plot Twist…"
    @State private var failed = false
    @State private var window: NSWindow?
    @State private var started = false

    /// the install estimate is only true before the bundled VM
    /// exists; on every later launch the window is just a start
    /// screen and quoting install times at the user is wrong
    private var isFirstLaunch: Bool {
        !FileManager.default.fileExists(atPath: UTMData.defaultStorageUrl.appendingPathComponent("Plot Twist.utm").path)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 14) {
                if !failed {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .colorScheme(.dark)
                }
                Text(status)
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                if !failed && isFirstLaunch {
                    Text("the first launch installs itself: about 8 to 20 minutes, and it restarts once on its own. after that, launches take under a minute.")
                        .font(.callout)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(24)
        }
        .frame(minWidth: 480, idealWidth: 720, minHeight: 300, idealHeight: 450)
        .overlay(BusyOverlay())
        .background(PlotTwistWindowAccessor { if window !== $0 { window = $0 } })
        .onAppear {
            guard !started else {
                return
            }
            started = true
            Task {
                do {
                    try await data.startBundledPlotTwist()
                    window?.orderOut(nil)
                } catch {
                    failed = true
                    status = error.localizedDescription
                }
            }
        }
    }
}

private struct PlotTwistWindowAccessor: NSViewRepresentable {
    let onWindow: (NSWindow?) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            onWindow(view.window)
        }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        DispatchQueue.main.async {
            onWindow(view.window)
        }
    }
}
