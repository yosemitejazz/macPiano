import SwiftUI

struct PianoKeyboard: View {
    @ObservedObject var piano: PianoEngine
    @ObservedObject var notes: NoteState

    private func blackOffset(_ n: Int, whites: [Int], whiteW: CGFloat, blackW: CGFloat) -> CGFloat {
        let before = whites.filter { $0 < n }.count
        return CGFloat(before) * whiteW - blackW / 2
    }

    private func letter(for n: Int, base: Int, scale: Scale?) -> String? {
        guard let scale = scale else { return KeyMap.labels[n - base] }
        guard let i = scale.letterIndex(for: n, base: base) else { return nil }
        return KeyMap.scaleLabels[i]
    }

    // Geometry of the keys that are shown. Normally the keys fill the width. In Touch Mode the keys have a physical
    // size (white about 23.5 mm), so only as many as fit are shown and the row is centered.
    struct KeyLayout {
        var whites: [Int]
        var blacks: [Int]
        var whiteW: CGFloat
        var blackW: CGFloat
        var originX: CGFloat
        var size: CGSize
    }

    private func layout(size: CGSize, whites: [Int], blacks: [Int]) -> KeyLayout {
        var touchOn = false
        if #available(macOS 27, *) { touchOn = piano.settings.touchMode }
        guard touchOn else {
            let w = size.width / CGFloat(whites.count)
            return KeyLayout(whites: whites, blacks: blacks, whiteW: w, blackW: w * 0.62, originX: 0, size: size)
        }
        let sizes = TouchMetrics.keySizes(pointsPerMM: piano.touchPointsPerMM)
        let n = min(whites.count, TouchMetrics.whiteKeyCount(fitting: size.width, whiteWidth: sizes.white))
        let shown = Array(whites.prefix(n))
        let originX = max(0, (size.width - CGFloat(n) * sizes.white) / 2)
        return KeyLayout(whites: shown, blacks: TouchMetrics.visibleBlacks(whites: shown, allBlacks: blacks),
                         whiteW: sizes.white, blackW: sizes.black, originX: originX, size: size)
    }

    // Which key is under a point (in the keyboard's own top-left space), and how far down it (for velocity)
    private func hit(_ point: CGPoint, _ l: KeyLayout) -> (note: Int, depth: Double)? {
        let p = CGPoint(x: point.x - l.originX, y: point.y)
        let width = l.whiteW * CGFloat(l.whites.count)
        if p.x < 0 || p.y < 0 || p.x >= width || p.y >= l.size.height { return nil }
        let blackH = l.size.height * 0.62
        if p.y < blackH {
            for b in l.blacks {
                let x = blackOffset(b, whites: l.whites, whiteW: l.whiteW, blackW: l.blackW)
                if p.x >= x && p.x < x + l.blackW { return (b, Double(p.y / blackH)) }
            }
        }
        let idx = min(l.whites.count - 1, Int(p.x / l.whiteW))
        return (l.whites[idx], Double(p.y / l.size.height))
    }

    // The mouse / trackpad drag. On macOS 27 it is limited to the pointer, so a finger on the screen is handled
    // by TouchBridge (one note per finger) and never also plays through here.
    private func pointerDrag() -> DragGesture {
        if #available(macOS 27, *) { return DragGesture(minimumDistance: 0, inputKinds: .pointer) }
        return DragGesture(minimumDistance: 0)
    }

    var body: some View {
        let start = piano.displayStart
        let scale = piano.scale
        let allNotes = Array(start...(start + 60))
        // With a scale on: one white key per scale degree and no black keys.
        let allWhites = scale?.keyboardNotes(displayStart: start) ?? allNotes.filter { !PianoEngine.isBlack($0) }
        let allBlacks = scale == nil ? allNotes.filter { PianoEngine.isBlack($0) } : []
        let active = notes.active
        let base = piano.baseNote
        let showLetters = piano.settings.showKeyLabels
        GeometryReader { geo in
            let l = layout(size: geo.size, whites: allWhites, blacks: allBlacks)
            let whites = l.whites
            let size = l.size
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    ForEach(whites.indices, id: \.self) { i in
                        let n = whites[i]
                        KeyView(isBlack: false, isFirst: i == 0, isLast: i == whites.count - 1, isRoot: scale != nil && n % 12 == 0, on: active.contains(n), letter: showLetters ? letter(for: n, base: base, scale: scale) : nil, noteLabel: n % 12 == 0 ? (scale != nil ? piano.soundingName(n) : piano.noteName(n)) : nil, accessName: piano.noteName(n), onTap: { piano.tap(n) })
                            .frame(width: l.whiteW, height: size.height)
                    }
                }
                .offset(x: l.originX)
                ForEach(l.blacks.indices, id: \.self) { j in
                    let n = l.blacks[j]
                    KeyView(isBlack: true, isFirst: false, isLast: false, on: active.contains(n), letter: showLetters ? KeyMap.labels[n - base] : nil, noteLabel: nil, accessName: piano.noteName(n), onTap: { piano.tap(n) })
                        .frame(width: l.blackW, height: size.height * 0.62)
                        .offset(x: l.originX + blackOffset(n, whites: whites, whiteW: l.whiteW, blackW: l.blackW))
                }
            }
            .frame(width: size.width, height: size.height)
            .contentShape(Rectangle())
            .background(
                TouchBridge(
                    onTouch: { phase, id, point in
                        if phase == .up { piano.touchEnded(id); return }
                        if let h = hit(point, l) { piano.touchTo(id, note: h.note, depth: h.depth) } else { piano.touchTo(id, note: nil) }
                    },
                    onFirstDirectTouch: { window in TouchSupport.askToTurnOnTouchMode(settings: piano.settings, window: window) },
                    onScreen: { ppm in if piano.touchPointsPerMM != ppm { piano.touchPointsPerMM = ppm } }
                )
            )
            .gesture(
                pointerDrag()
                    .onChanged { g in
                        if let h = hit(g.location, l) {
                            piano.mouseTo(h.note, depth: h.depth)
                        } else {
                            piano.mouseTo(nil)
                        }
                    }
                    .onEnded { _ in
                        piano.mouseTo(nil)
                    }
            )
        }
    }
}
