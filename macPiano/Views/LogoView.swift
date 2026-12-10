import SwiftUI
import AppKit

// The macPiano wordmark (Logo in Assets.xcassets, from assets/macPiano.svg), tinted to match light or dark mode.
struct LogoView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var flags = ExperimentalFlags.shared
    private static let image: NSImage? = {
        guard let img = NSImage(named: "Logo") else { return nil }
        img.isTemplate = true
        return img
    }()

    var body: some View {
        if flags.isOn(.logoSymbol) {
            // Experimental: an SF Symbol in the logo's slot (same 24 pt height, same gray, left-aligned).
            Image(systemName: flags.logoSymbolName)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .foregroundColor(colorScheme == .dark ? .primary : .secondary)
                .frame(height: 24)
                .fixedSize()
                .layoutPriority(1)
                .accessibilityLabel("macPiano")
        } else if let img = LogoView.image {
            Image(nsImage: img)
                .renderingMode(.template)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .foregroundColor(colorScheme == .dark ? .primary : .secondary)   // gray in light mode only (standing instruction, Round 40)
                .frame(width: 24 * img.size.width / max(img.size.height, 1), height: 24)
                .fixedSize()
                .layoutPriority(1)
                .accessibilityLabel("macPiano")
        } else {
            Text("macPiano").font(.system(size: 22, weight: .bold, design: .rounded))
        }
    }
}
