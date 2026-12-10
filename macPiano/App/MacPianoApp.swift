import SwiftUI
import AppKit

@main
struct MacPianoApp: App {
    @StateObject private var piano = PianoEngine()
    @StateObject private var updates = UpdateChecker.shared
    @Environment(\.openWindow) private var openWindow

    init() {
        // One window only: no tabs, so View > Show Tab Bar cannot create more windows.
        NSWindow.allowsAutomaticWindowTabbing = false
        // Carry settings over from the old bundle ID (com.yosemite.macpiano), once.
        let d = UserDefaults.standard
        if d.object(forKey: "migratedFromOldBundleID") == nil {
            if let old = d.persistentDomain(forName: "com.yosemite.macpiano") {
                for (k, v) in old where d.object(forKey: k) == nil { d.set(v, forKey: k) }
            }
            d.set(true, forKey: "migratedFromOldBundleID")
        }
    }

    var body: some Scene {
        Window("macPiano", id: "main") {
            ContentView(piano: piano)
                .onAppear { NSApp.activate(ignoringOtherApps: true) }
        }
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .appInfo) {
                Button("About macPiano") {
                    openWindow(id: "about")
                    NSApp.activate(ignoringOtherApps: true)
                }
                Button("Check for Updates…") { updates.check() }
                    .disabled(updates.isChecking)
                Toggle("Include Beta Releases", isOn: $updates.includeBeta)
            }
            CommandGroup(replacing: .help) {
                Button("Reset Input") { piano.panic() }
                    .keyboardShortcut(".", modifiers: .command)
            }
        }
        Window("About macPiano", id: "about") {
            AboutView()
        }
        .windowResizability(.contentSize)
        Settings {
            SettingsView(piano: piano, settings: piano.settings)
        }
    }
}
