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

    // Which key is under the pointer, and how far down it (for velocity)
    private func hit(_ p: CGPoint, size: CGSize, whites: [Int], blacks: [Int]) -> (note: Int, depth: Double)? {
        if p.x < 0 || p.y < 0 || p.x >= size.width || p.y >= size.height { return nil }
        let whiteW = size.width / CGFloat(whites.count)
        let blackW = whiteW * 0.62
        let blackH = size.height * 0.62
        if p.y < blackH {
            for b in blacks {
                let x = blackOffset(b, whites: whites, whiteW: whiteW, blackW: blackW)
                if p.x >= x && p.x < x + blackW { return (b, Double(p.y / blackH)) }
            }
        }
        let idx = min(whites.count - 1, Int(p.x / whiteW))
        return (whites[idx], Double(p.y / size.height))
    }

    var body: some View {
        let start = piano.displayStart
        let scale = piano.scale
        let allNotes = Array(start...(start + 60))
        // With a scale on: one white key per scale degree and no black keys.
        let whites = scale?.keyboardNotes(displayStart: start) ?? allNotes.filter { !PianoEngine.isBlack($0) }
        let blacks = scale == nil ? allNotes.filter { PianoEngine.isBlack($0) } : []
        let active = notes.active
        let base = piano.baseNote
        let showLetters = piano.settings.showKeyLabels
        GeometryReader { geo in
            let size = geo.size
            let whiteW = size.width / CGFloat(whites.count)
            let blackW = whiteW * 0.62
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    ForEach(whites.indices, id: \.self) { i in
                        let n = whites[i]
                        KeyView(isBlack: false, isFirst: i == 0, isLast: i == whites.count - 1, isRoot: scale != nil && n % 12 == 0, on: active.contains(n), letter: showLetters ? letter(for: n, base: base, scale: scale) : nil, noteLabel: n % 12 == 0 ? (scale != nil ? piano.soundingName(n) : piano.noteName(n)) : nil, accessName: piano.noteName(n), onTap: { piano.tap(n) })
                            .frame(width: whiteW, height: size.height)
                    }
                }
                ForEach(blacks.indices, id: \.self) { j in
                    let n = blacks[j]
                    KeyView(isBlack: true, isFirst: false, isLast: false, on: active.contains(n), letter: showLetters ? KeyMap.labels[n - base] : nil, noteLabel: nil, accessName: piano.noteName(n), onTap: { piano.tap(n) })
                        .frame(width: blackW, height: size.height * 0.62)
                        .offset(x: blackOffset(n, whites: whites, whiteW: whiteW, blackW: blackW))
                }
            }
            .frame(width: size.width, height: size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        if let h = hit(g.location, size: size, whites: whites, blacks: blacks) {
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
