import SwiftUI
import AppKit

// The macPiano wordmark (Logo in Assets.xcassets, from assets/macPiano.svg), tinted to match light or dark mode.
struct LogoView: View {
    private static let image: NSImage? = {
        guard let img = NSImage(named: "Logo") else { return nil }
        img.isTemplate = true
        return img
    }()

    var body: some View {
        if let img = LogoView.image {
            Image(nsImage: img)
                .renderingMode(.template)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .foregroundColor(.primary)
                .frame(height: 26)
                .accessibilityLabel("macPiano")
        } else {
            Text("macPiano").font(.system(size: 22, weight: .bold, design: .rounded))
        }
    }
}
