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

    // "Turn on Touch Mode?" as a sheet on the window. The answer is remembered; a dismissed sheet leaves the question open.
    static func askToTurnOnTouchMode(settings: AppSettings, window: NSWindow?) {
        guard settings.touchPrompt == 0, !settings.touchMode, let window = window, window.attachedSheet == nil else { return }
        let alert = NSAlert()
        alert.messageText = "Turn on Touch Mode?"
        alert.informativeText = "Bigger keys sized for your fingers."
        alert.addButton(withTitle: "Turn On")
        alert.addButton(withTitle: "Not Now")
        alert.beginSheetModal(for: window) { response in
            let on = response == .alertFirstButtonReturn
            settings.touchMode = on
            settings.touchPrompt = on ? 1 : 2
        }
    }
}

enum TouchPhase { case down, move, up }

// Sits behind the keyboard (same frame, flipped so y grows downward like SwiftUI). It does not take part in hit
// testing, so mouse events reach the SwiftUI gesture as before. Its only job is to hang a direct-touch gesture
// recognizer on the window's content view and to report the screen's physical scale.
struct TouchBridge: NSViewRepresentable {
    var onTouch: (TouchPhase, Int, CGPoint) -> Void
    var onFirstDirectTouch: (NSWindow?) -> Void
    var onScreen: (CGFloat?) -> Void

    func makeNSView(context: Context) -> TouchHostView { TouchHostView() }

    func updateNSView(_ view: TouchHostView, context: Context) {
        view.onTouch = onTouch
        view.onFirstDirectTouch = onFirstDirectTouch
        view.onScreen = onScreen
        view.reportScreen()
    }

    static func dismantleNSView(_ view: TouchHostView, coordinator: ()) { view.detach() }
}

final class TouchHostView: NSView {
    var onTouch: (TouchPhase, Int, CGPoint) -> Void = { _, _, _ in }
    var onFirstDirectTouch: (NSWindow?) -> Void = { _ in }
    var onScreen: (CGFloat?) -> Void = { _ in }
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
        if #available(macOS 27, *), let content = window.contentView {
            content.exclusiveGestureBehavior = .notExclusive
            let r = DirectTouchRecognizer(host: self)
            content.addGestureRecognizer(r)
            recognizer = r
            recognizerOwner = content
        }
    }

    func detach() {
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
@available(macOS 27, *)
final class DirectTouchRecognizer: NSGestureRecognizer {
    private weak var host: TouchHostView?
    private var tracked: [(identity: any NSObjectProtocol, id: Int)] = []
    private var nextID = 1
    private var announced = false
    private var lastLocation = NSPoint.zero

    init(host: TouchHostView) {
        self.host = host
        super.init(target: nil, action: nil)
        allowedTouchTypes = .direct
        delaysPrimaryMouseButtonEvents = false
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func index(of identity: any NSObjectProtocol) -> Int? {
        tracked.firstIndex { $0.identity.isEqual(identity) }
    }

    private func directTouches(_ event: NSEvent, _ phase: NSTouch.Phase) -> [NSTouch] {
        event.touches(matching: phase, in: nil).filter { $0.type == .direct }
    }

    override func touchesBegan(with event: NSEvent) {
        guard let host = host else { return }
        let touches = directTouches(event, .began)
        if !touches.isEmpty && !announced {
            announced = true
            host.onFirstDirectTouch(host.window)
        }
        for t in touches {
            let p = t.location(in: host)
            lastLocation = p
            guard host.bounds.contains(p) else { continue }   // began outside the keyboard: not ours
            let id = nextID
            nextID += 1
            tracked.append((t.identity, id))
            host.onTouch(.down, id, p)
            if state == .possible { state = .began }
        }
    }

    override func touchesMoved(with event: NSEvent) {
        guard let host = host else { return }
        for t in directTouches(event, .moved) {
            guard let i = index(of: t.identity) else { continue }
            let p = t.location(in: host)
            lastLocation = p
            host.onTouch(.move, tracked[i].id, p)
        }
        if !tracked.isEmpty && (state == .began || state == .changed) { state = .changed }
    }

    private func finish(_ event: NSEvent, _ phase: NSTouch.Phase) {
        guard let host = host else { return }
        for t in directTouches(event, phase) {
            guard let i = index(of: t.identity) else { continue }
            host.onTouch(.up, tracked[i].id, lastLocation)
            tracked.remove(at: i)
        }
        if tracked.isEmpty && (state == .began || state == .changed) { state = .ended }
    }

    override func touchesEnded(with event: NSEvent) { finish(event, .ended) }
    override func touchesCancelled(with event: NSEvent) { finish(event, .cancelled) }

    override func location(in view: NSView?) -> NSPoint {
        guard let host = host else { return lastLocation }
        return view == nil || view === host ? lastLocation : host.convert(lastLocation, to: view)
    }

    override func reset() {
        // Never leave a finger's note sounding if the recognizer is reset mid-touch.
        if let host = host { for t in tracked { host.onTouch(.up, t.id, lastLocation) } }
        tracked.removeAll()
        super.reset()
    }
}
