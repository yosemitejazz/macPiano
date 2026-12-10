import SwiftUI
import AppKit

// The About window: banners and the Ko-fi badge come from Assets.xcassets (compiled into Assets.car).
enum AboutImages {
    static let appLight = NSImage(named: "AboutMacPianoLight")
    static let appDark = NSImage(named: "AboutMacPianoDark")
    static let leafLight = NSImage(named: "AboutLeafLight")
    static let leafDark = NSImage(named: "AboutLeafDark")
    static let kofiLight = NSImage(named: "AboutKofiLight")
    static let kofiDark = NSImage(named: "AboutKofiDark")
}

// An asset-catalog image (light and dark variants) that opens a web page when clicked.
struct LinkedImage: View {
    let light: NSImage?
    let dark: NSImage?
    let width: CGFloat
    let url: URL
    let label: String
    @Environment(\.colorScheme) private var scheme
    @Environment(\.controlActiveState) private var activeState

    var body: some View {
        if let img = (scheme == .dark ? dark : light) {
            Button {
                NSWorkspace.shared.open(url)
            } label: {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: width)
            }
            .buttonStyle(.plain)
            .onHover { inside in
                if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
            .accessibilityLabel(label)
            .accessibilityHint("Opens in your browser")
            .allowsHitTesting(activeState != .inactive)
        }
    }
}

struct AboutView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.controlActiveState) private var activeState
    private let repoURL = URL(string: "https://github.com/yosemitejazz/macPiano")!

    private var version: String { "Version " + AppVersion.currentDisplay }

    private var heart: Color {
        return scheme == .dark ? Color(red: 0xA4 / 255.0, green: 0xAC / 255.0, blue: 0x96 / 255.0)
                               : Color(red: 0x59 / 255.0, green: 0x61 / 255.0, blue: 0x4B / 255.0)
    }

    var body: some View {
        VStack(spacing: 0) {
            LinkedImage(light: AboutImages.appLight, dark: AboutImages.appDark, width: 320,
                        url: URL(string: "https://www.leaf.industries/macPiano")!, label: "macPiano")
            LinkedImage(light: AboutImages.leafLight, dark: AboutImages.leafDark, width: 320,
                        url: URL(string: "https://www.leaf.industries")!, label: "Leaf Company")
            VStack(spacing: 18) {
                VStack(spacing: 2) {
                    Text(version)
                    if AppVersion.isBeta { Text("Beta").foregroundColor(.secondary) }
                    Text("Made using Claude Sonnet 5.5")
                }
                LinkedImage(light: AboutImages.kofiLight, dark: AboutImages.kofiDark, width: 258,
                            url: URL(string: "https://ko-fi.com/yosemitejazz")!, label: "Support me on Ko-fi")
                VStack(spacing: 4) {
                    Text("Copyright © 2026 Leaf Company. All rights reserved.")
                    VStack(spacing: 0) {
                        Text("Made with ") + Text("♥").foregroundColor(heart) + Text(" for the Monochrome Projects.")
                        HStack(spacing: 0) {
                            Text("by Leaf Company. check the ")
                            Link("GitHub repo", destination: repoURL)
                                .allowsHitTesting(activeState != .inactive)
                        }
                    }
                }
            }
            .font(.system(size: 11))
            .multilineTextAlignment(.center)
            .padding(.vertical, 20)
            .padding(.horizontal, 12)
        }
        .frame(width: 320)
        .fixedSize()
        .background(Color(nsColor: .windowBackgroundColor))
        .background(AboutWindowSetup())
        // First time About is opened: the Experimental tab appears in Settings (no visible change here).
        .onAppear { ExperimentalFlags.shared.unlock() }
    }
}

// A standard About window: fixed size, only the close button works.
struct AboutWindowSetup: NSViewRepresentable {
    final class V: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.apply() }
        }
        func apply() {
            guard let w = window else { return }
            w.styleMask.remove(.resizable)
            w.standardWindowButton(.miniaturizeButton)?.isEnabled = false
            w.standardWindowButton(.zoomButton)?.isEnabled = false
            let size = w.contentRect(forFrameRect: w.frame).size
            w.contentMinSize = size
            w.contentMaxSize = size
        }
    }
    func makeNSView(context: Context) -> NSView { return V() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
