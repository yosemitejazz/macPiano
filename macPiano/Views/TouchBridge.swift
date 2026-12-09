import SwiftUI
import AppKit

// Direct touch support (macOS 27: a touchscreen Mac or an iPad used as a Sidecar touch display).
// Facts this relies on (Apple TN3212 and the macOS 27 SDK headers): direct touches reach an app only through
// gesture recognizers, not through the responder chain or event monitors; a recognizer receives
// touchesBegan/Moved/Ended/Cancelled with NSTouch objects; recognizers are exclusive per view hierarchy unless the
// view says exclusiveGestureBehavior = .notExclusive. Everything here is guarded with #available(macOS 27, *); on
// older systems nothing is installed and the keyboard behaves as before. NOT tested on real touch hardware.

enum TouchSupport {
    // True if macOS 27 reports a multi-touch screen (it does for every screen while a Sidecar touch display is connected).
    static var isAvailable: Bool {
        if #available(macOS 27, *) {
            return NSScreen.screens.contains { $0.touchCapabilities.contains(.multiTouch) }
        }
        return false
    }

    // Points per millimetre of a screen from its physical size (EDID via CGDisplayScreenSize); nil if unknown or absurd.
    static func pointsPerMM(for screen: NSScreen?) -> CGFloat? {
        guard let screen = screen,
              let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
        let mm = CGDisplayScreenSize(CGDirectDisplayID(number.uint32Value))
        return TouchMetrics.pointsPerMM(screenMM: mm, screenPoints: screen.frame.size)
    }

    // A finger touched the screen: Mouse Mode may ask / switch to Touch Mode (Settings: "When the other input is used").
    static func touchWasUsed(settings: AppSettings, window: NSWindow?) {
        switch ModeSwitch.action(policy: settings.modeSwitchPolicy, event: .touchUsed, touchMode: settings.touchMode,
                                 touchPrompt: settings.touchPrompt, askedThisLaunch: false) {
        case .none: return
        case .switchNow:
            settings.touchMode = true
            settings.touchPrompt = 1
        case .ask:
            guard let window = window, window.attachedSheet == nil else { return }
            let alert = NSAlert()
            alert.messageText = "Turn on Touch Mode?"
            alert.informativeText = "Bigger keys sized for your fingers."
            alert.addButton(withTitle: "Turn On")
            alert.addButton(withTitle: "Not Now")
            alert.showsSuppressionButton = true
            alert.suppressionButton?.title = "Don't ask again"
            alert.beginSheetModal(for: window) { response in
                let on = response == .alertFirstButtonReturn
                settings.touchMode = on
                settings.touchPrompt = on ? 1 : 2
                let suppress = alert.suppressionButton?.state == .on
                if let p = ModeSwitch.policyAfterAnswer(suppress: suppress, switched: on) { settings.modeSwitch = p.rawValue }
            }
        }
    }
}

extension TouchSupport {
    // Turns the system's direct-touch gestures (Mission Control swipe up, etc.) off for one window while Touch Mode
    // is on. NSWindow.disablesDirectTouchSystemGestures is documented public API (macOS 27.3+, "Disables
    // direct-touch system gestures when this window is visible", Apple Tech Talk "Bring Touch to your Mac app");
    // the Xcode 27.2 SDK does not declare it yet, so it is reached by its documented name behind a
    // respondsToSelector check (no-op where it is missing). Replace by the plain property once built with the
    // 27.3 SDK. Affects touch screens / Sidecar only, never the trackpad. Returns whether the window took it.
    @discardableResult
    static func setDirectTouchSystemGesturesDisabled(_ disabled: Bool, on window: NSWindow) -> Bool {
        guard #available(macOS 27, *) else { return false }
        guard window.responds(to: NSSelectorFromString("setDisablesDirectTouchSystemGestures:")) else { return false }
        window.setValue(disabled, forKey: "disablesDirectTouchSystemGestures")
        return true
    }
}

extension TouchSupport {
    private static var askedAboutMouseMode = false

    // The keyboard was just played with a mouse or trackpad: Touch Mode may ask (once per launch) / switch back to Mouse Mode.
    static func mouseWasUsed(settings: AppSettings, window: NSWindow?) {
        switch ModeSwitch.action(policy: settings.modeSwitchPolicy, event: .mouseUsed, touchMode: settings.touchMode,
                                 touchPrompt: settings.touchPrompt, askedThisLaunch: askedAboutMouseMode) {
        case .none: return
        case .switchNow:
            settings.touchMode = false
            settings.touchPrompt = 2
        case .ask:
            guard let window = window, window.attachedSheet == nil else { return }
            askedAboutMouseMode = true
            let alert = NSAlert()
            alert.messageText = "Switch back to Mouse Mode?"
            alert.informativeText = "Touch Mode shows bigger keys sized for fingers. Mouse Mode shows the full keyboard."
            alert.addButton(withTitle: "Switch")
            alert.addButton(withTitle: "Keep Touch Mode")
            alert.showsSuppressionButton = true
            alert.suppressionButton?.title = "Don't ask again"
            alert.beginSheetModal(for: window) { response in
                let switched = response == .alertFirstButtonReturn
                if switched {
                    settings.touchMode = false
                    settings.touchPrompt = 2
                }
                let suppress = alert.suppressionButton?.state == .on
                if let p = ModeSwitch.policyAfterAnswer(suppress: suppress, switched: switched) { settings.modeSwitch = p.rawValue }
            }
        }
    }
}

enum TouchPhase { case down, move, up }
enum ScrollPhase { case changed, ended }

// Sits behind the keyboard (same frame, flipped so y grows downward like SwiftUI). It does not take part in hit
// testing, so mouse events reach the SwiftUI gesture as before. Its only job is to hang a direct-touch gesture
// recognizer on the window's content view and to report the screen's physical scale.
struct TouchBridge: NSViewRepresentable {
    var onTouch: (TouchPhase, Int, CGPoint) -> Void
    var onFirstDirectTouch: (NSWindow?) -> Void
    var onScreen: (CGFloat?) -> Void
    // Sideways scrolling in Touch Mode: dx in points, positive = the content follows the fingers to the right.
    var scrollEnabled: Bool   // Touch Mode on AND the Scroll switch on
    var touchModeOn: Bool     // Touch Mode on (system gestures off while it is)
    var onScroll: (ScrollPhase, CGFloat) -> Void

    func makeNSView(context: Context) -> TouchHostView { TouchHostView() }

    func updateNSView(_ view: TouchHostView, context: Context) {
        view.onTouch = onTouch
        view.onFirstDirectTouch = onFirstDirectTouch
        view.onScreen = onScreen
        view.scrollEnabled = scrollEnabled
        view.touchModeOn = touchModeOn
        view.onScroll = onScroll
        view.applySystemGestures()
        view.reportScreen()
    }

    static func dismantleNSView(_ view: TouchHostView, coordinator: ()) { view.detach() }
}

final class TouchHostView: NSView {
    var onTouch: (TouchPhase, Int, CGPoint) -> Void = { _, _, _ in }
    var onFirstDirectTouch: (NSWindow?) -> Void = { _ in }
    var onScreen: (CGFloat?) -> Void = { _ in }
    var scrollEnabled = false   // Touch Mode on and the Scroll switch on
    var touchModeOn = false
    private weak var gestureWindow: NSWindow?
    var onScroll: (ScrollPhase, CGFloat) -> Void = { _, _ in }
    private var scrollMonitor: Any?
    private var trackpadScrolling = false
    private var endScrollWork: DispatchWorkItem?
    private var recognizer: NSGestureRecognizer?
    private weak var recognizerOwner: NSView?
    private var observers: [NSObjectProtocol] = []

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        detach()
        guard let window = window else { return }
        let nc = NotificationCenter.default
        for name in [NSWindow.didChangeScreenNotification, NSWindow.didMoveNotification, NSWindow.didChangeBackingPropertiesNotification] {
            observers.append(nc.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in self?.reportScreen() })
        }
        observers.append(nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.reportScreen() })
        reportScreen()
        applySystemGestures()
        // Trackpad / Magic Mouse two-finger sideways scroll over the keyboard (Touch Mode only).
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            self?.handleScroll(event) ?? event
        }
        if #available(macOS 27, *), let content = window.contentView {
            content.exclusiveGestureBehavior = .notExclusive
            let r = DirectTouchRecognizer(host: self)
            content.addGestureRecognizer(r)
            recognizer = r
            recognizerOwner = content
        }
    }

    // Returns nil when the event is used here. Only horizontal gestures that start over the keyboard are used.
    private func handleScroll(_ event: NSEvent) -> NSEvent? {
        guard scrollEnabled, let window = window, event.window === window else { return event }
        let momentum = event.momentumPhase != []
        let begins = event.phase.contains(.began) || event.phase == .mayBegin
        if begins {
            let p = convert(event.locationInWindow, from: nil)
            trackpadScrolling = bounds.contains(p) && abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
        } else if event.phase == [] && !momentum {
            // A mouse wheel (no phases): sideways wheel/shift-wheel steps.
            let p = convert(event.locationInWindow, from: nil)
            guard bounds.contains(p), abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) else { return event }
            // Wheel steps arrive one by one with no phases: follow them, and snap shortly after the last one.
            endScrollWork?.cancel()
            onScroll(.changed, event.hasPreciseScrollingDeltas ? event.scrollingDeltaX : event.scrollingDeltaX * 10)
            let work = DispatchWorkItem { [weak self] in self?.onScroll(.ended, 0) }
            endScrollWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
            return nil
        }
        guard trackpadScrolling else { return event }
        endScrollWork?.cancel()
        if event.scrollingDeltaX != 0 { onScroll(.changed, event.scrollingDeltaX) }
        if event.momentumPhase.contains(.ended) || event.momentumPhase.contains(.cancelled) {
            finishTrackpadScroll()
        } else if event.phase.contains(.ended) || event.phase.contains(.cancelled) {
            // Momentum events may follow; if none arrive shortly the gesture is over.
            let work = DispatchWorkItem { [weak self] in self?.finishTrackpadScroll() }
            endScrollWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: work)
        }
        return nil
    }

    private func finishTrackpadScroll() {
        guard trackpadScrolling else { return }
        trackpadScrolling = false
        onScroll(.ended, 0)
    }

    // System touch gestures are off for the window only while Touch Mode is on.
    func applySystemGestures() {
        if let w = window, touchModeOn {
            if TouchSupport.setDirectTouchSystemGesturesDisabled(true, on: w) { gestureWindow = w }
        } else if let w = gestureWindow {
            TouchSupport.setDirectTouchSystemGesturesDisabled(false, on: w)
            gestureWindow = nil
        }
    }

    func detach() {
        if let w = gestureWindow {
            TouchSupport.setDirectTouchSystemGesturesDisabled(false, on: w)
            gestureWindow = nil
        }
        if let m = scrollMonitor { NSEvent.removeMonitor(m) }
        scrollMonitor = nil
        for o in observers { NotificationCenter.default.removeObserver(o) }
        observers = []
        if let r = recognizer { recognizerOwner?.removeGestureRecognizer(r) }
        recognizer = nil
        recognizerOwner = nil
    }

    func reportScreen() {
        let ppm = TouchSupport.pointsPerMM(for: window?.screen)
        DispatchQueue.main.async { [weak self] in self?.onScreen(ppm) }
    }

    deinit { detach() }
}

// One recognizer for all fingers. It watches the whole window (so the first touch anywhere can offer Touch Mode)
// but only follows touches that begin inside the keyboard. Each finger gets a small integer id.
// A finger plays notes (and glides across keys) until the Scroll switch is on and it moves sideways (alone, or as
// a pair; see TouchScrollRule): then its note is released and it scrolls the keyboard; a finger still down after
// a pair breaks up does nothing until it lifts. With the Scroll switch off nothing ever scrolls.
@available(macOS 27, *)
final class DirectTouchRecognizer: NSGestureRecognizer {
    private enum Mode { case note, scroll, ignored }
    private struct Finger {
        var identity: any NSObjectProtocol
        var id: Int
        var start: NSPoint
        var last: NSPoint
        var mode: Mode
    }

    private weak var host: TouchHostView?
    private var fingers: [Finger] = []
    private var nextID = 1
    private var lastLocation = NSPoint.zero
    private var scrolling = false
    private var scrollMeanX: CGFloat = 0

    init(host: TouchHostView) {
        self.host = host
        super.init(target: nil, action: nil)
        allowedTouchTypes = .direct
        delaysPrimaryMouseButtonEvents = false
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func index(of identity: any NSObjectProtocol) -> Int? {
        fingers.firstIndex { $0.identity.isEqual(identity) }
    }

    private func directTouches(_ event: NSEvent, _ phase: NSTouch.Phase) -> [NSTouch] {
        event.touches(matching: phase, in: nil).filter { $0.type == .direct }
    }

    private func meanX(of mode: Mode) -> CGFloat {
        let xs = fingers.filter { $0.mode == mode }.map { $0.last.x }
        return xs.isEmpty ? 0 : xs.reduce(0, +) / CGFloat(xs.count)
    }

    override func touchesBegan(with event: NSEvent) {
        guard let host = host else { return }
        let touches = directTouches(event, .began)
        if !touches.isEmpty && fingers.isEmpty {   // a new touch sequence (no finger down yet)
            host.onFirstDirectTouch(host.window)
        }
        for t in touches {
            let p = t.location(in: host)
            lastLocation = p
            guard host.bounds.contains(p) else { continue }   // began outside the keyboard: not ours
            let id = nextID
            nextID += 1
            if scrolling {
                fingers.append(Finger(identity: t.identity, id: id, start: p, last: p, mode: .ignored))   // extra finger during a scroll
            } else {
                fingers.append(Finger(identity: t.identity, id: id, start: p, last: p, mode: .note))
                host.onTouch(.down, id, p)
            }
            if state == .possible { state = .began }
        }
    }

    override func touchesMoved(with event: NSEvent) {
        guard let host = host else { return }
        for t in directTouches(event, .moved) {
            guard let i = index(of: t.identity) else { continue }
            let p = t.location(in: host)
            lastLocation = p
            fingers[i].last = p
            if fingers[i].mode == .note { host.onTouch(.move, fingers[i].id, p) }
        }
        if host.scrollEnabled { updateScroll(host) }
        if !fingers.isEmpty && (state == .began || state == .changed) { state = .changed }
    }

    private func updateScroll(_ host: TouchHostView) {
        if scrolling {
            let mean = meanX(of: .scroll)
            host.onScroll(.changed, mean - scrollMeanX)
            scrollMeanX = mean
            return
        }
        let notes = fingers.indices.filter { fingers[$0].mode == .note }
        guard notes.count == fingers.count, notes.count == 1 || notes.count == 2 else { return }
        let moves = notes.map { CGSize(width: fingers[$0].last.x - fingers[$0].start.x, height: fingers[$0].last.y - fingers[$0].start.y) }
        guard TouchScrollRule.shouldBegin(moves: moves, scrollOn: host.scrollEnabled) else { return }
        // Becomes a scroll: stop the note(s) (no glissando) and follow the finger(s) from here.
        for i in notes {
            host.onTouch(.up, fingers[i].id, fingers[i].last)
            fingers[i].mode = .scroll
        }
        scrolling = true
        scrollMeanX = meanX(of: .scroll)
    }

    private func finish(_ event: NSEvent, _ phase: NSTouch.Phase) {
        guard let host = host else { return }
        for t in directTouches(event, phase) {
            guard let i = index(of: t.identity) else { continue }
            let f = fingers.remove(at: i)
            if f.mode == .note { host.onTouch(.up, f.id, lastLocation) }
            if f.mode == .scroll && scrolling {
                scrolling = false
                host.onScroll(.ended, 0)
                // The other finger of the pair keeps doing nothing until it lifts.
                for j in fingers.indices where fingers[j].mode == .scroll { fingers[j].mode = .ignored }
            }
        }
        if fingers.isEmpty && (state == .began || state == .changed) { state = .ended }
    }

    override func touchesEnded(with event: NSEvent) { finish(event, .ended) }
    override func touchesCancelled(with event: NSEvent) { finish(event, .cancelled) }

    override func location(in view: NSView?) -> NSPoint {
        guard let host = host else { return lastLocation }
        return view == nil || view === host ? lastLocation : host.convert(lastLocation, to: view)
    }

    override func reset() {
        // Never leave a finger's note sounding (or a scroll half-done) if the recognizer is reset mid-touch.
        if let host = host {
            for f in fingers where f.mode == .note { host.onTouch(.up, f.id, lastLocation) }
            if scrolling { host.onScroll(.ended, 0) }
        }
        fingers.removeAll()
        scrolling = false
        super.reset()
    }
}
