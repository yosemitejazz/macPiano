import SwiftUI

struct PianoKeyboard: View {
    @ObservedObject var piano: PianoEngine
    @ObservedObject var notes: NoteState
    @ObservedObject var scroll: TouchScrollState

    private func blackOffset(_ n: Int, whites: [Int], whiteW: CGFloat, blackW: CGFloat) -> CGFloat {
        let before = whites.filter { $0 < n }.count
        return CGFloat(before) * whiteW - blackW / 2
    }

    private func letter(for n: Int, base: Int, scale: Scale?) -> String? {
        guard let scale = scale else { return KeyMap.labels[n - base] }
        guard let i = scale.letterIndex(for: n, base: base) else { return nil }
        return KeyMap.scaleLabels[i]
    }

    // Geometry of the keys that are drawn. Normally the keys fill the width. In Touch Mode the keys have a physical
    // size (see TouchMetrics) and the keyboard is a window onto the long key strip: as many whole keys as fit are
    // shown, stretched a little to fill the width exactly, and two-finger / trackpad sideways scrolling moves the window.
    struct KeyLayout {
        var whites: [Int]        // white keys drawn, left to right (in Touch Mode a slice of the strip, incl. keys partly or fully off screen)
        var blacks: [Int]
        var whiteW: CGFloat
        var blackW: CGFloat
        var originX: CGFloat     // x of the left edge of whites[0] (negative when it is scrolled off)
        var size: CGSize
        var edgeFirst: Int?      // keys whose outer top corner is rounded (the first / last visible key, when exactly at the edge)
        var edgeLast: Int?
    }

    private func layout(size: CGSize, strip: [Int], allBlacks: [Int], touchOn: Bool) -> KeyLayout {
        guard touchOn else {
            let w = size.width / CGFloat(strip.count)
            return KeyLayout(whites: strip, blacks: allBlacks, whiteW: w, blackW: w * 0.62, originX: 0, size: size,
                             edgeFirst: strip.first, edgeLast: strip.last)
        }
        let wanted = TouchMetrics.keySizes(pointsPerMM: piano.touchPointsPerMM, size: TouchKeySize(rawValue: piano.settings.touchKeySize) ?? .default)
        let fit = TouchMetrics.fit(width: size.width, wanted: wanted, total: strip.count)
        var sc = scroll.state
        sc.configure(total: strip.count, visible: fit.count)
        let off = sc.offset
        let first = Int(off.rounded(.down))
        let atRest = off - CGFloat(first) < 0.001
        let lo = max(0, first - 1)
        let hi = min(strip.count - 1, first + fit.count)
        let slice = Array(strip[lo...hi])
        let low = slice.first ?? 0, high = slice.last ?? 0
        let blacks = TouchMetrics.visibleBlacks(whites: slice, allBlacks: allBlacks.filter { $0 > low && $0 < high })
        return KeyLayout(whites: slice, blacks: blacks, whiteW: fit.whiteW, blackW: fit.blackW,
                         originX: (CGFloat(lo) - off) * fit.whiteW, size: size,
                         edgeFirst: atRest ? strip[first] : nil,
                         edgeLast: atRest ? strip[min(strip.count - 1, first + fit.count - 1)] : nil)
    }

    // Which key is under a point (in the keyboard's own top-left space), and how far down it (for velocity)
    private func hit(_ point: CGPoint, _ l: KeyLayout) -> (note: Int, depth: Double)? {
        if point.x < 0 || point.y < 0 || point.x >= l.size.width || point.y >= l.size.height { return nil }
        let p = CGPoint(x: point.x - l.originX, y: point.y)
        let blackH = l.size.height * 0.62
        if p.y < blackH {
            for b in l.blacks {
                let x = blackOffset(b, whites: l.whites, whiteW: l.whiteW, blackW: l.blackW)
                if p.x >= x && p.x < x + l.blackW { return (b, Double(p.y / blackH)) }
            }
        }
        let idx = Int((p.x / l.whiteW).rounded(.down))
        guard idx >= 0 && idx < l.whites.count else { return nil }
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
        let touchOn = piano.touchModeOn
        // Mouse keyboard: 61 notes from displayStart. Touch Mode: the whole 88-key strip (A0...C8), scrolled.
        // With a scale on: one white key per scale degree and no black keys.
        let allNotes = Array(start...(start + 60))
        let allWhites = touchOn ? piano.touchStrip : (scale?.keyboardNotes(displayStart: start) ?? allNotes.filter { !PianoEngine.isBlack($0) })
        let allBlacks = scale != nil ? [] : (touchOn ? KeyStrip.blackNotes : allNotes.filter { PianoEngine.isBlack($0) })
        let active = notes.active
        let base = piano.baseNote
        let showLetters = (KeyLetters(rawValue: piano.settings.keyLetters) ?? .both).shows(touchMode: touchOn)
        GeometryReader { geo in
            let l = layout(size: geo.size, strip: allWhites, allBlacks: allBlacks, touchOn: touchOn)
            let size = l.size
            ZStack(alignment: .topLeading) {
                ForEach(Array(l.whites.enumerated()), id: \.element) { i, n in
                    KeyView(isBlack: false, isFirst: n == l.edgeFirst, isLast: n == l.edgeLast, isRoot: scale != nil && n % 12 == 0, on: active.contains(n), letter: showLetters ? letter(for: n, base: base, scale: scale) : nil, noteLabel: n % 12 == 0 ? (scale != nil ? piano.soundingName(n) : piano.noteName(n)) : nil, accessName: piano.noteName(n), onTap: { piano.tap(n) })
                        .frame(width: l.whiteW, height: size.height)
                        .offset(x: l.originX + CGFloat(i) * l.whiteW)
                        .transition(.identity)
                }
                ForEach(l.blacks, id: \.self) { n in
                    KeyView(isBlack: true, isFirst: false, isLast: false, on: active.contains(n), letter: showLetters ? KeyMap.labels[n - base] : nil, noteLabel: nil, accessName: piano.noteName(n), onTap: { piano.tap(n) })
                        .frame(width: l.blackW, height: size.height * 0.62)
                        .offset(x: l.originX + blackOffset(n, whites: l.whites, whiteW: l.whiteW, blackW: l.blackW))
                        .transition(.identity)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipped()
            .contentShape(Rectangle())
            .onChange(of: touchOn, initial: true) { _, _ in syncScroll(l, total: allWhites.count, touchOn: touchOn) }
            .onChange(of: l.whiteW) { _, _ in syncScroll(l, total: allWhites.count, touchOn: touchOn) }
            .onChange(of: piano.settings.scaleID) { _, _ in syncScroll(l, total: allWhites.count, touchOn: touchOn) }
            .background(
                TouchBridge(
                    onTouch: { phase, id, point in
                        if phase == .up { piano.touchEnded(id); return }
                        if let h = hit(point, l) { piano.touchTo(id, note: h.note, depth: h.depth) } else { piano.touchTo(id, note: nil) }
                    },
                    onFirstDirectTouch: { window in TouchSupport.touchWasUsed(settings: piano.settings, window: window) },
                    onScreen: { ppm in if piano.touchPointsPerMM != ppm { piano.touchPointsPerMM = ppm } },
                    scrollEnabled: touchOn && piano.settings.touchScroll,
                    touchModeOn: touchOn,
                    onScroll: { phase, dx in
                        switch phase {
                        case .changed: scroll.state.pan(byKeys: -dx / l.whiteW)
                        case .ended: withAnimation(.easeOut(duration: 0.2)) { scroll.state.snap() }
                        }
                    }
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
                        // Mouse or trackpad used: in Touch Mode this may ask / switch back to Mouse Mode (Settings: "When the other input is used").
                        TouchSupport.mouseWasUsed(settings: piano.settings, window: NSApp.keyWindow)
                    }
            )
        }
    }

    // Tells the engine how many keys the strip has and how many are visible; it clamps the scroll and, when the
    // mode or scale changed, scrolls to the keys the computer keyboard plays.
    private func syncScroll(_ l: KeyLayout, total: Int, touchOn: Bool) {
        guard touchOn else { return }
        let n = max(1, Int((l.size.width / l.whiteW).rounded()))
        DispatchQueue.main.async { piano.configureTouchScroll(total: total, visible: n) }
    }
}
