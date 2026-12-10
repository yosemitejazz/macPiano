import SwiftUI
import AppKit

// Check for Updates... (manual only, no background checks). Asks GitHub for the releases, then shows either the
// 'update available' window (version, release name, notes, Download / Later) or a native alert.
@MainActor
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()
    @Published private(set) var isChecking = false
    @Published var includeBeta = BetaPreference.isOn() { didSet { BetaPreference.set(includeBeta) } }
    private var window: NSWindow?

    func check() {
        guard !isChecking else { return }
        isChecking = true
        Task {
            defer { isChecking = false }
            do {
                let releases = try await UpdateLogic.fetch()
                if let release = UpdateLogic.newest(in: releases, than: AppVersion.current, includeBeta: includeBeta) {
                    showUpdate(release)
                } else {
                    alert("macPiano is up to date", "You have the latest version: macPiano " + AppVersion.currentDisplay + ".")
                }
            } catch {
                let text = (error as? UpdateError)?.errorDescription ?? error.localizedDescription
                alert("Couldn't check for updates", text, style: .warning)
            }
        }
    }

    private func alert(_ title: String, _ text: String, style: NSAlert.Style = .informational) {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.alertStyle = style
        a.addButton(withTitle: "OK")
        a.runModal()
    }

    private func showUpdate(_ release: GitHubRelease) {
        window?.close()
        let view = UpdateView(release: release,
                              download: { [weak self] in NSWorkspace.shared.open(release.downloadURL); self?.window?.close() },
                              later: { [weak self] in self?.window?.close() })
        let w = NSWindow(contentViewController: NSHostingController(rootView: view))
        w.title = "Software Update"
        w.styleMask = [.titled, .closable]
        w.isReleasedWhenClosed = false
        w.center()
        window = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }
}

struct UpdateView: View {
    let release: GitHubRelease
    let download: () -> Void
    let later: () -> Void

    private var blocks: [ReleaseNotes.Block] { ReleaseNotes.blocks(from: release.body ?? "") }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("A new version of macPiano is available")
                    .font(.headline)
                Text("macPiano " + (release.version?.display ?? release.tagName) + " is available. You have " + AppVersion.currentDisplay + ".")
                    .font(.callout)
                    .foregroundColor(.secondary)
            }
            Text(release.title).font(.system(size: 13, weight: .semibold))
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if blocks.isEmpty {
                        Text("No release notes.").foregroundColor(.secondary)
                    }
                    ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                        switch block {
                        case .heading(let t):
                            Text(ReleaseNotes.attributed(t)).font(.system(size: 13, weight: .semibold)).padding(.top, 4)
                        case .bullet(let t):
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text("•")
                                Text(ReleaseNotes.attributed(t))
                            }
                        case .paragraph(let t):
                            Text(ReleaseNotes.attributed(t))
                        }
                    }
                }
                .font(.system(size: 12))
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
                .padding(10)
            }
            .frame(height: 180)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.06)))
            HStack {
                Spacer()
                Button("Later", action: later).keyboardShortcut(.cancelAction)
                Button("Download", action: download).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 440)
    }
}
