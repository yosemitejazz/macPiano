import SwiftUI
import AppKit

// Piano key colours: slightly dimmed white keys in dark mode so they do not glare.
enum KeyColors {
    private static func dynamic(_ light: CGFloat, _ dark: CGFloat) -> Color {
        return Color(nsColor: NSColor(name: nil, dynamicProvider: { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(white: (isDark ? dark : light) / 255.0, alpha: 1.0)
        }))
    }
    static let white = dynamic(0xFA, 0xFE)        // #FAFAFA light, #FEFEFE dark
    // Root keys of the scale keyboard: clearly darker than a normal white key
    static let root = dynamic(0xCC, 0xBD)         // #CCCCCC light, #BDBDBD dark
    static let outline = dynamic(0xE5, 0xE5)      // #E5E5E5 both modes
    static let black = dynamic(0x12, 0x12)        // #121212 both modes
    static let labelOnWhite = Color(nsColor: NSColor(white: 0.30, alpha: 1.0))
}

// A rectangle with its own corner radius for each corner.
struct KeyShape: Shape {
    var topLeft: CGFloat = 0
    var topRight: CGFloat = 0
    var bottomLeft: CGFloat = 0
    var bottomRight: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let limit = min(rect.width, rect.height) / 2
        let tl = min(topLeft, limit)
        let tr = min(topRight, limit)
        let bl = min(bottomLeft, limit)
        let br = min(bottomRight, limit)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + tl, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - tr, y: rect.minY))
        if tr > 0 {
            p.addRelativeArc(center: CGPoint(x: rect.maxX - tr, y: rect.minY + tr), radius: tr, startAngle: .degrees(-90), delta: .degrees(90))
        }
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - br))
        if br > 0 {
            p.addRelativeArc(center: CGPoint(x: rect.maxX - br, y: rect.maxY - br), radius: br, startAngle: .degrees(0), delta: .degrees(90))
        }
        p.addLine(to: CGPoint(x: rect.minX + bl, y: rect.maxY))
        if bl > 0 {
            p.addRelativeArc(center: CGPoint(x: rect.minX + bl, y: rect.maxY - bl), radius: bl, startAngle: .degrees(90), delta: .degrees(90))
        }
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + tl))
        if tl > 0 {
            p.addRelativeArc(center: CGPoint(x: rect.minX + tl, y: rect.minY + tl), radius: tl, startAngle: .degrees(180), delta: .degrees(90))
        }
        p.closeSubpath()
        return p
    }
}

// One piano key. White keys are rounded at the bottom only (the first and last key also round their
// outer top corner). Black keys are rounded at the bottom only. Only white keys have a gray outline,
// and a pressed key is filled with the accent color over its outline.
struct KeyView: View {
    let isBlack: Bool
    let isFirst: Bool
    let isLast: Bool
    var isRoot: Bool = false
    let on: Bool
    let letter: String?
    let noteLabel: String?
    let accessName: String
    let onTap: () -> Void

    private var shape: KeyShape {
        if isBlack {
            return KeyShape(topLeft: 0, topRight: 0, bottomLeft: 4, bottomRight: 4)
        }
        return KeyShape(topLeft: isFirst ? 4 : 0, topRight: isLast ? 4 : 0, bottomLeft: 4, bottomRight: 4)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            shape.fill(isBlack ? KeyColors.black : (isRoot ? KeyColors.root : KeyColors.white))
            shape.fill(Color.accentColor).opacity(on ? 1 : 0)
            if !isBlack {
                shape.stroke(KeyColors.outline, lineWidth: 1).clipShape(shape).opacity(on ? 0 : 1)
            }
            VStack(spacing: 2) {
                if let letter = letter {
                    Text(letter).font(.system(size: 13, weight: .semibold))
                }
                if let noteLabel = noteLabel {
                    Text(noteLabel).font(.system(size: 10))
                }
            }
            .foregroundColor((isBlack || on) ? Color.white : KeyColors.labelOnWhite)
            .padding(.bottom, 6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessName)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onTap() }
    }
}
