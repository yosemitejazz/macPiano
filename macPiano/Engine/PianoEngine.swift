import SwiftUI
import AVFoundation
import CoreMIDI
import AppKit
import UniformTypeIdentifiers
import Combine
import CoreAudio

// MARK: - Engine: audio, keyboard, MIDI

final class PianoEngine: ObservableObject {
    static let appleGM = URL(fileURLWithPath: "/System/Library/Components/CoreAudio.component/Contents/Resources/gs_instruments.dls")

    static let gmNames: [String] = ("Acoustic Grand Piano,Bright Acoustic Piano,Electric Grand Piano,Honky-tonk Piano,Electric Piano 1,Electric Piano 2,Harpsichord,Clavinet,Celesta,Glockenspiel,Music Box,Vibraphone,Marimba,Xylophone,Tubular Bells,Dulcimer,Drawbar Organ,Percussive Organ,Rock Organ,Church Organ,Reed Organ,Accordion,Harmonica,Tango Accordion,Nylon Guitar,Steel Guitar,Jazz Guitar,Clean Guitar,Muted Guitar,Overdriven Guitar,Distortion Guitar,Guitar Harmonics,Acoustic Bass,Fingered Bass,Picked Bass,Fretless Bass,Slap Bass 1,Slap Bass 2,Synth Bass 1,Synth Bass 2,Violin,Viola,Cello,Contrabass,Tremolo Strings,Pizzicato Strings,Orchestral Harp,Timpani,String Ensemble 1,String Ensemble 2,Synth Strings 1,Synth Strings 2,Choir Aahs,Voice Oohs,Synth Voice,Orchestra Hit,Trumpet,Trombone,Tuba,Muted Trumpet,French Horn,Brass Section,Synth Brass 1,Synth Brass 2,Soprano Sax,Alto Sax,Tenor Sax,Baritone Sax,Oboe,English Horn,Bassoon,Clarinet,Piccolo,Flute,Recorder,Pan Flute,Blown Bottle,Shakuhachi,Whistle,Ocarina,Square Lead,Saw Lead,Calliope Lead,Chiff Lead,Charang Lead,Voice Lead,Fifths Lead,Bass and Lead,New Age Pad,Warm Pad,Polysynth Pad,Choir Pad,Bowed Pad,Metallic Pad,Halo Pad,Sweep Pad,Rain FX,Soundtrack FX,Crystal FX,Atmosphere FX,Brightness FX,Goblins FX,Echoes FX,Sci-Fi FX,Sitar,Banjo,Shamisen,Koto,Kalimba,Bagpipe,Fiddle,Shanai,Tinkle Bell,Agogo,Steel Drums,Woodblock,Taiko Drum,Melodic Tom,Synth Drum,Reverse Cymbal,Guitar Fret Noise,Breath Noise,Seashore,Bird Tweet,Telephone Ring,Helicopter,Applause,Gunshot").components(separatedBy: ",")

    static let appleGMPresets: [Preset] = gmNames.enumerated().map { item in
        Preset(id: item.offset, title: String(item.offset + 1) + ". " + item.element, name: item.element, msb: 0x79, lsb: 0, program: item.offset)
    }

    static let pm = String(Character(UnicodeScalar(UInt8(0xB1))))

    static func noteName(_ n: Int, middleC: Int = 3, sharps: Bool = false) -> String {
        let octave = Int((Double(n) / 12).rounded(.down))
        return NoteNames.pitchClass(n, sharps: sharps) + String(octave - 5 + middleC)   // middleC 3 = Logic convention (60 = C3), 4 = scientific (60 = C4)
    }

    static let gmFamilies = ["Piano", "Chromatic Percussion", "Organ", "Guitar", "Bass", "Strings", "Ensemble", "Brass", "Reed", "Pipe", "Synth Lead", "Synth Pad", "Synth Effects", "Ethnic", "Percussive", "Sound Effects"]

    static func isBlack(_ n: Int) -> Bool {
        return [1, 3, 6, 8, 10].contains(n % 12)
    }

    // UMP message size in 32-bit words, indexed by message type
    private static let umpWords = [1, 1, 1, 2, 2, 4, 1, 1, 2, 2, 2, 3, 3, 4, 4, 4]

    // Published UI state
    @Published var octaveShift = 0
    let touchScroll = TouchScrollState()
    @Published var touchPointsPerMM: CGFloat? = nil   // physical scale of the window's screen (nil = unknown); used by Touch Mode
    let levels = LevelState()
    var velocity: Int {
        get { return levels.velocity }
        set { levels.velocity = newValue }
    }
    var volume: Double {
        get { return levels.volume }
        set { levels.volume = newValue }
    }
    // Pedal sources (lock, Space/Tab, mouse on the pill, MIDI CC64); down if any is down.
    @Published private(set) var pedal = PedalState() {
        didSet {
            guard pedal.isDown != oldValue.isDown else { return }
            sampler.sendController(64, withValue: pedal.isDown ? 127 : 0, onChannel: 0)
        }
    }
    var sustainOn: Bool { pedal.isDown }
    let noteState = NoteState()
    var activeNotes: Set<Int> {
        get { return noteState.active }
        set { noteState.active = newValue }
    }
    @Published var presets: [Preset] = PianoEngine.appleGMPresets { didSet { updateVelocityLock() } }
    @Published var presetIndex = 0 { didSet { updateVelocityLock() } }
    @Published var bendRange = 2
    @Published var soundFontName = "Apple GM (built in)"
    @Published var isLoading = false
    @Published var statusMessage = ""
    @Published var midiSources: [String] = []
    @Published var recentFonts: [String] = []
    @Published var outputDevices: [AudioOutputDevice] = []
    @Published var midiDevices: [MIDIInputInfo] = []
    let settings = AppSettings()
    private var cancellables = Set<AnyCancellable>()
    private var sounding: [Int: Int] = [:]
    private var menuTracking = false

    let bend = BendState()
    private(set) var soundFontURL: URL? = nil

    private let engine = AVAudioEngine()
    private let sampler = AVAudioUnitSampler()
    private let loadQueue = DispatchQueue(label: "macpiano.soundfont", qos: .userInitiated)
    private var heldKeys: [UInt16: Int] = [:]
    private var downKeys = Set<UInt16>()
    private var polledDown = Set<UInt16>()
    private var keyPollTimer: Timer?
    private let debugLog = UserDefaults.standard.bool(forKey: "debug")
    private var mouseNote: Int? = nil
    private var monitor: Any?
    private var mouseMonitor: Any?
    private var mouseDownInApp = false   // a mouse button went down in a macPiano window and is still held
    private var bendTimer: Timer?
    private var bendTarget: Double?
    private var lastRawBend = 8192
    private var midiClient = MIDIClientRef()
    private var midiPort = MIDIPortRef()

    var baseNote: Int { return 60 + 12 * octaveShift }
    var scale: Scale? { return Scale.find(settings.scaleID) }
    var sharps: Bool { return settings.accidentals == 1 }
    func noteName(_ n: Int) -> String { return PianoEngine.noteName(n, middleC: settings.middleC, sharps: sharps) }
    // Name of the note a scale key sounds as (transpose included): the key's root shows as e.g. E♭3 at +3.
    func soundingName(_ n: Int) -> String { return noteName(n + settings.transpose) }
    var chordName: String? {
        return ChordNamer.name(notes: activeNotes.map { $0 + settings.transpose }, major7Style: settings.major7Style, sharps: sharps)
    }
    // True when Touch Mode is on and this macOS supports it (macOS 27); the keys then come from the scrollable strip.
    var touchModeOn: Bool {
        if #available(macOS 27, *) { return settings.touchMode }
        return false
    }
    // The long strip of keys Touch Mode scrolls over (see KeyStrip).
    var touchStrip: [Int] { return KeyStrip.notes(scale: scale) }
    // Octave label. Normally the range the computer keys play (A..' from the base C). In Touch Mode it is the range
    // of keys visible on screen, so label, letters and keys always agree.
    var octaveLabel: String {
        if touchModeOn, let r = touchScroll.state.visibleIndices {
            let strip = touchStrip
            if r.upperBound < strip.count {
                let name: (Int) -> String = scale != nil ? soundingName : noteName
                return name(strip[r.lowerBound]) + " to " + name(strip[r.upperBound])
            }
        }
        return noteName(baseNote) + " to " + noteName(baseNote + 17)
    }
    // Scroll the Touch Mode keyboard so the keys the computer keyboard plays (letters) are at the left edge.
    func revealBase(animated: Bool = false) {
        let strip = touchStrip
        let index = KeyStrip.index(ofFirstAtOrAbove: baseNote, in: strip)
        if animated {
            withAnimation(.easeOut(duration: 0.2)) { touchScroll.state.reveal(index: index) }
        } else {
            touchScroll.state.reveal(index: index)
        }
    }
    // Called by the keyboard view when its width, the mode or the scale changes.
    private var touchStripKey = ""
    func configureTouchScroll(total: Int, visible: Int) {
        let key = settings.scaleID + "|" + String(touchModeOn)
        var st = touchScroll.state
        st.configure(total: total, visible: visible)
        let first = touchStripKey != key
        touchStripKey = key
        // The octave must not follow the intermediate positions here (a fresh strip starts at offset 0): reveal the
        // current base first, then take the octave from where the view ended up (the same unless the strip's end clamps).
        syncOctaveSuspended = true
        if st != touchScroll.state { touchScroll.state = st }
        if first { revealBase() }
        syncOctaveSuspended = false
        syncOctaveToScroll(touchScroll.state)
    }
    private var syncOctaveSuspended = false
    var displayStart: Int { return max(0, min(60, baseNote - 24)) }

    init() {
        let defaults = UserDefaults.standard
        bendRange = defaults.integer(forKey: "bendRange") == 1 ? 1 : 2
        recentFonts = defaults.stringArray(forKey: "recentFonts") ?? []
        velocity = settings.defaultVelocity
        var url: URL? = nil
        if let path = defaults.string(forKey: "soundFontPath"), FileManager.default.fileExists(atPath: path) {
            url = URL(fileURLWithPath: path)
        }
        var preferred: (Int, Int, Int)? = nil
        if defaults.object(forKey: "presetProgram") != nil {
            preferred = (defaults.integer(forKey: "presetMSB"), defaults.integer(forKey: "presetLSB"), defaults.integer(forKey: "presetProgram"))
        }
        setupAudio()
        openBank(url, preferred: preferred)
        setupMIDI()
        startKeyboardCapture()
        startKeyPolling()
        startFocusWatch()
        setupSettingsObservers()
        flagsObserver = ExperimentalFlags.shared.$values.sink { [weak self] _ in
            DispatchQueue.main.async { self?.updateVelocityLock() }
        }
        updateVelocityLock()
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.panic(keepLock: true)   // switching apps must not drop the pedal lock
        }
    }

    // MARK: Audio

    private func setupAudio() {
        engine.attach(sampler)
        engine.connect(sampler, to: engine.mainMixerNode, format: nil)
        engine.mainMixerNode.outputVolume = Float(volume)
        startEngine()
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            self?.startEngine()
        }
    }

    private func startEngine() {
        if engine.isRunning { return }
        do {
            try engine.start()
        } catch {
            statusMessage = "Audio engine error: " + error.localizedDescription
        }
    }

    func setVolume(_ v: Double) {
        volume = v
        engine.mainMixerNode.outputVolume = Float(v)
    }

    // MARK: Sound banks and presets

    private func performLoad(_ p: Preset, from url: URL) -> (ok: Bool, message: String) {
        let attempts = [(p.msb, p.lsb), (0x79, 0), (0, 0)]
        var lastError = ""
        for (n, a) in attempts.enumerated() {
            do {
                try sampler.loadSoundBankInstrument(at: url, program: UInt8(p.program), bankMSB: UInt8(a.0), bankLSB: UInt8(a.1))
                return (true, n == 0 ? "" : "Loaded using a fallback bank mapping")
            } catch {
                lastError = error.localizedDescription
            }
        }
        return (false, "Could not load " + url.lastPathComponent + ": " + lastError)
    }

    // Opens a bank file (nil = built-in Apple GM), reads its preset list, loads one preset.
    func openBank(_ url: URL?, preferred: (Int, Int, Int)? = nil) {
        isLoading = true
        loadQueue.async { [weak self] in
            guard let self = self else { return }
            let target = url ?? PianoEngine.appleGM
            var list = url == nil ? PianoEngine.appleGMPresets : BankReader.presets(in: target)
            var message = ""
            if list.isEmpty {
                list = PianoEngine.appleGMPresets
                message = "Could not read preset names from this file; showing General MIDI numbers"
            }
            var index = 0
            if let p = preferred, let found = list.firstIndex(where: { $0.msb == p.0 && $0.lsb == p.1 && $0.program == p.2 }) {
                index = found
            }
            let result = self.performLoad(list[index], from: target)
            DispatchQueue.main.async {
                self.isLoading = false
                if result.ok {
                    self.presets = list
                    self.presetIndex = index
                    self.soundFontURL = url
                    self.soundFontName = url?.lastPathComponent ?? "Apple GM (built in)"
                    self.updateVelocityLock()   // soundFontURL is set now (built-in or not)
                    self.statusMessage = result.message.isEmpty ? message : result.message
                    self.rememberFont(url)
                    self.sendBendRange()
                    self.saveSelection()
                } else {
                    self.statusMessage = result.message
                }
            }
        }
    }

    func selectPreset(_ i: Int) {
        guard i >= 0 && i < presets.count else { return }
        let p = presets[i]
        let url = soundFontURL ?? PianoEngine.appleGM
        isLoading = true
        loadQueue.async { [weak self] in
            guard let self = self else { return }
            let result = self.performLoad(p, from: url)
            DispatchQueue.main.async {
                self.isLoading = false
                if result.ok {
                    self.presetIndex = i
                    self.statusMessage = result.message
                    self.sendBendRange()
                    self.saveSelection()
                } else {
                    self.statusMessage = result.message
                }
            }
        }
    }

    // MIDI program change from a hardware keyboard
    private func selectProgramNumber(_ n: Int) {
        var match: Int? = nil
        if presetIndex < presets.count {
            let cur = presets[presetIndex]
            match = presets.firstIndex(where: { $0.program == n && $0.msb == cur.msb && $0.lsb == cur.lsb })
        }
        if match == nil {
            match = presets.firstIndex(where: { $0.program == n })
        }
        if let m = match { selectPreset(m) }
    }

    private func saveSelection() {
        let defaults = UserDefaults.standard
        if let url = soundFontURL {
            defaults.set(url.path, forKey: "soundFontPath")
        } else {
            defaults.removeObject(forKey: "soundFontPath")
        }
        if presetIndex < presets.count {
            let p = presets[presetIndex]
            defaults.set(p.msb, forKey: "presetMSB")
            defaults.set(p.lsb, forKey: "presetLSB")
            defaults.set(p.program, forKey: "presetProgram")
        }
    }

    func chooseSoundFont() {
        let panel = NSOpenPanel()
        panel.title = "Choose a SoundFont (.sf2) or DLS bank"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [UTType(filenameExtension: "sf2"), UTType(filenameExtension: "dls")].compactMap { $0 }
        if panel.runModal() == .OK, let url = panel.url {
            openBank(url)
        }
    }

    func useBuiltInSound() {
        openBank(nil)
    }

    var keysBlocked = false
    var isBuiltInBank: Bool { return soundFontURL == nil }

    func dismissStatus() {
        statusMessage = ""
    }

    func stepPreset(_ delta: Int) {
        if presets.isEmpty { return }
        selectPreset((presetIndex + delta + presets.count) % presets.count)
    }

    // Used by VoiceOver to play a key once
    func tap(_ note: Int) {
        noteOn(note)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.noteOff(note)
        }
    }

    static let builtInID = "builtin"

    var currentFontID: String {
        return soundFontURL?.path ?? PianoEngine.builtInID
    }

    var recentEntries: [RecentFont] {
        return recentFonts.filter { FileManager.default.fileExists(atPath: $0) }.map { RecentFont(id: $0, name: URL(fileURLWithPath: $0).lastPathComponent) }
    }

    private func rememberFont(_ url: URL?) {
        guard let url = url else { return }
        var list = recentFonts.filter { $0 != url.path }
        list.insert(url.path, at: 0)
        if list.count > settings.maxRecents { list = Array(list.prefix(settings.maxRecents)) }
        recentFonts = list
        UserDefaults.standard.set(list, forKey: "recentFonts")
    }

    func openRecent(_ id: String) {
        if id == PianoEngine.builtInID {
            useBuiltInSound()
            return
        }
        if FileManager.default.fileExists(atPath: id) {
            openBank(URL(fileURLWithPath: id))
        } else {
            statusMessage = "That file no longer exists: " + URL(fileURLWithPath: id).lastPathComponent
            recentFonts.removeAll { $0 == id }
            UserDefaults.standard.set(recentFonts, forKey: "recentFonts")
        }
    }

    func clearRecents() {
        recentFonts = []
        UserDefaults.standard.removeObject(forKey: "recentFonts")
    }

    private func trimRecents() {
        if recentFonts.count > settings.maxRecents {
            recentFonts = Array(recentFonts.prefix(settings.maxRecents))
            UserDefaults.standard.set(recentFonts, forKey: "recentFonts")
        }
    }

    // MARK: Settings hooks

    private func setupSettingsObservers() {
        settings.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &cancellables)
        touchScroll.$state.sink { [weak self] st in self?.syncOctaveToScroll(st) }.store(in: &cancellables)   // Touch Mode: scroll position sets the octave
        settings.$a4.dropFirst().sink { [weak self] _ in DispatchQueue.main.async { self?.sendBendRange() } }.store(in: &cancellables)
        settings.$outputDeviceUID.dropFirst().sink { [weak self] uid in DispatchQueue.main.async { self?.applyOutputDevice(uid) } }.store(in: &cancellables)
        settings.$midiDisabled.dropFirst().sink { [weak self] _ in DispatchQueue.main.async { self?.connectMIDISources() } }.store(in: &cancellables)
        settings.$maxRecents.dropFirst().sink { [weak self] _ in DispatchQueue.main.async { self?.trimRecents() } }.store(in: &cancellables)
        if !settings.outputDeviceUID.isEmpty { applyOutputDevice(settings.outputDeviceUID) }
        settings.$appearance.dropFirst().sink { [weak self] _ in DispatchQueue.main.async { self?.applyAppearance() } }.store(in: &cancellables)
        applyAppearance()
        NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            self?.menuTracking = true
        }
        NotificationCenter.default.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            self?.menuTracking = false
        }
        refreshOutputDevices()
    }

    func applyAppearance() {
        switch settings.appearance {
        case 1:
            NSApplication.shared.appearance = NSAppearance(named: .aqua)
        case 2:
            NSApplication.shared.appearance = NSAppearance(named: .darkAqua)
        default:
            NSApplication.shared.appearance = nil
        }
    }

    func refreshOutputDevices() {
        outputDevices = PianoEngine.listOutputDevices()
    }

    private static func deviceString(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String {
        var addr = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var cf: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        if AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &cf) != noErr { return "" }
        if let c = cf { return c.takeRetainedValue() as String }
        return ""
    }

    private static func listOutputDevices() -> [AudioOutputDevice] {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        if AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) != noErr { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        if AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids) != noErr { return [] }
        var out: [AudioOutputDevice] = []
        for id in ids {
            var streams = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
            var streamSize: UInt32 = 0
            if AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &streamSize) != noErr || streamSize == 0 { continue }
            let uid = deviceString(id, kAudioDevicePropertyDeviceUID)
            if uid.isEmpty { continue }
            let name = deviceString(id, kAudioObjectPropertyName)
            out.append(AudioOutputDevice(id: id, uid: uid, name: name.isEmpty ? uid : name))
        }
        return out
    }

    private static func defaultOutputDevice() -> AudioDeviceID? {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        if AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &device) != noErr { return nil }
        return device
    }

    func applyOutputDevice(_ uid: String) {
        var target: AudioDeviceID? = nil
        if uid.isEmpty {
            target = PianoEngine.defaultOutputDevice()
        } else {
            target = PianoEngine.listOutputDevices().first(where: { $0.uid == uid })?.id
        }
        guard let device = target else {
            statusMessage = "That output device is not available, using the system default"
            return
        }
        engine.stop()
        do {
            try engine.outputNode.auAudioUnit.setDeviceID(device)
            statusMessage = ""
        } catch {
            statusMessage = "Could not switch output device: " + error.localizedDescription
        }
        startEngine()
    }

    // MARK: Notes

    // Harpsichord lock (see VelocityPolicy): recomputed when the preset or the experimental flag changes.
    private var flagsObserver: AnyCancellable?
    func updateVelocityLock() {
        var harpsichord = false
        if presetIndex < presets.count {
            let p = presets[presetIndex]
            harpsichord = VelocityPolicy.isHarpsichord(name: p.name, program: p.program, msb: p.msb, builtIn: isBuiltInBank)
        }
        let locked = VelocityPolicy.isLocked(harpsichord: harpsichord, controlEnabled: ExperimentalFlags.shared.isOn(.harpsichordVelocity))
        if levels.velocityLocked != locked { levels.velocityLocked = locked }
    }

    func noteOn(_ note: Int, velocity v: Int? = nil) {
        guard note >= 0 && note <= 127 else { return }
        // Every source (keys, mouse, touch, MIDI) ends up here, so the harpsichord lock covers them all.
        let vel = VelocityPolicy.effective(requested: v ?? velocity, locked: levels.velocityLocked)
        if let old = sounding[note] {
            sampler.stopNote(UInt8(old), onChannel: 0)
        }
        let s = note + settings.transpose
        if s >= 0 && s <= 127 {
            sampler.startNote(UInt8(s), withVelocity: UInt8(vel), onChannel: 0)
            sounding[note] = s
        }
        activeNotes.insert(note)
    }

    func noteOff(_ note: Int) {
        guard note >= 0 && note <= 127 else { return }
        if let s = sounding.removeValue(forKey: note) {
            sampler.stopNote(UInt8(s), onChannel: 0)
        }
        activeNotes.remove(note)
    }

    // Mouse: one note follows the pointer, so you can drag across keys
    // depth is how far down the key the pointer is (0 = back edge, 1 = front edge)
    func mouseTo(_ note: Int?, depth: Double = 1.0) {
        if note == mouseNote { return }
        if let old = mouseNote { noteOff(old) }
        mouseNote = note
        if let n = note {
            noteOn(n, velocity: positionVelocity(depth: depth))
        }
    }

    // Velocity from where the key was hit (shared by mouse and touch); nil = use the velocity slider.
    private func positionVelocity(depth: Double) -> Int? {
        guard settings.mouseVelocityByPosition else { return nil }
        let softest = 20.0
        let loudest = Double(max(velocity, 21))
        return Int(softest + (loudest - softest) * min(1.0, max(0.0, depth)))
    }

    // Direct touch (macOS 27): every finger plays its own note and slides across keys; the mouse above stays
    // single-note. Same position-based velocity rule as the mouse.
    private var touchNotes = TouchNotes()
    func touchTo(_ id: Int, note: Int?, depth: Double = 1.0) {
        let change = touchNotes.move(id, to: note)
        if let off = change.off { noteOff(off) }
        if let on = change.on { noteOn(on, velocity: positionVelocity(depth: depth)) }
    }
    func touchEnded(_ id: Int) { touchTo(id, note: nil) }

    func panic(keepLock: Bool = false) {
        for s in sounding.values {
            sampler.stopNote(UInt8(s), onChannel: 0)
        }
        sounding.removeAll()
        activeNotes.removeAll()
        heldKeys.removeAll()
        mouseNote = nil
        _ = touchNotes.clear()
        pedal = PedalState(locked: keepLock && pedal.locked)   // releases every source; Reset Input also unlocks
        bendTarget = nil
        applyBend(0)
        sampler.sendController(123, withValue: 0, onChannel: 0)
    }

    func shiftOctave(_ delta: Int) {
        guard KeyInputPolicy.octaveShiftActive(touchMode: touchModeOn) else { return }   // Touch Mode: the scroll position sets the octave
        let limit = settings.octaveRange
        octaveShift = max(-limit, min(limit, octaveShift + delta))
    }

    // Touch Mode: the computer-keyboard octave follows the scroll position (see ScrollOctave). Called on every change
    // of the visible window (live while scrolling, on snapping, on resize, mode and scale changes).
    func syncOctaveToScroll(_ st: KeyScroll) {
        guard touchModeOn, st.total > 0, !syncOctaveSuspended else { return }
        guard let shift = ScrollOctave.octaveShift(firstIndex: st.firstIndex, strip: touchStrip, limit: settings.octaveRange) else { return }
        if shift != octaveShift { octaveShift = shift }
    }

    func changeVelocity(_ delta: Int) {
        if levels.velocityLocked { return }
        velocity = max(1, min(127, velocity + delta))
    }

    // MARK: Sustain and pitch bend

    func setPedalLocked(_ on: Bool) { pedal.setLocked(on) }
    func setPedalMouse(_ on: Bool) { pedal.setMouse(on) }

    func setBendRange(_ semitones: Int) {
        bendRange = semitones
        sendBendRange()
        UserDefaults.standard.set(semitones, forKey: "bendRange")
    }

    // Standard MIDI RPN 0 (pitch bend sensitivity)
    private func sendBendRange() {
        sampler.sendController(101, withValue: 0, onChannel: 0)
        sampler.sendController(100, withValue: 0, onChannel: 0)
        sampler.sendController(6, withValue: UInt8(bendRange), onChannel: 0)
        sampler.sendController(38, withValue: 0, onChannel: 0)
        sampler.sendController(101, withValue: 127, onChannel: 0)
        sampler.sendController(100, withValue: 127, onChannel: 0)
        sampler.globalTuning = Float(1200.0 * log2(settings.a4 / 440.0))
    }

    private func applyRawBend(_ raw: Int) {
        let r = max(0, min(16383, raw))
        if r == lastRawBend { return }
        lastRawBend = r
        bend.value = r >= 8192 ? Double(r - 8192) / 8191.0 : Double(r - 8192) / 8192.0
        sampler.sendPitchBend(UInt16(r), onChannel: 0)
    }

    private func applyBend(_ v: Double) {
        let c = max(-1.0, min(1.0, v))
        let raw = c >= 0 ? 8192 + Int((c * 8191).rounded()) : 8192 + Int((c * 8192).rounded())
        applyRawBend(raw)
    }

    // direct control (the bend slider)
    func setBend(_ v: Double) {
        bendTarget = nil
        applyBend(v)
    }

    // smooth ramp to a target (keys 1 / 2, slider release)
    func setBendTarget(_ t: Double) {
        bendTarget = t
        if bendTimer == nil {
            let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.stepBend() }
            RunLoop.main.add(timer, forMode: .common)
            bendTimer = timer
        }
    }

    private func stepBend() {
        guard let target = bendTarget else {
            bendTimer?.invalidate()
            bendTimer = nil
            return
        }
        let current = bend.value
        let step = target == 0 ? max(0.35, settings.bendSpeed * 3.0) : settings.bendSpeed
        if abs(target - current) <= step {
            bendTarget = nil
            applyBend(target)
            bendTimer?.invalidate()
            bendTimer = nil
        } else {
            applyBend(current + (target > current ? step : -step))
        }
    }

    // MARK: Computer keyboard

    // Key events normally arrive through the NSEvent monitor, and only while macPiano owns the keyboard.
    // While a mouse button is held down on a control, macOS can stop delivering key events to the app, which
    // left notes unplayable or stuck. So a timer also polls the real key state. The poll reads the physical
    // keyboard whoever has focus (Spotlight, Raycast, input methods ... keep macPiano active and key), so it
    // may only START keys while a mouse button pressed inside macPiano is held (KeyInputPolicy); it always
    // takes RELEASES. Both paths feed handleKeyDown / handleKeyUp, and downKeys makes sure each press or
    // release is applied only once. Losing key-window status releases every computer-key note
    // (releaseComputerKeys); MIDI notes and the pedal lock are untouched.

    private func log(_ text: String) {
        if !debugLog { return }
        let line = String(format: "%.3f ", Date().timeIntervalSince1970) + text + String(Character(UnicodeScalar(UInt8(10))))
        let path = "/tmp/macpiano.log"
        if let data = line.data(using: .utf8) {
            if let handle = FileHandle(forWritingAtPath: path) {
                handle.seekToEndOfFile()
                handle.write(data)
                handle.closeFile()
            } else {
                FileManager.default.createFile(atPath: path, contents: data)
            }
        }
    }

    private func isActiveKey(_ code: UInt16) -> Bool {
        return KeyInputPolicy.isActiveKey(code, sustainKey: settings.sustainKey)
    }

    private func keysSuspended() -> Bool {
        if keysBlocked || menuTracking || !NSApp.isActive || NSApp.modalWindow != nil { return true }
        guard let window = NSApp.keyWindow else { return true }
        return window.title != "macPiano"
    }

    // Plain, unmapped key presses in the piano window are dropped here so they never travel the responder
    // chain to the system error beep. Command/Control/Option shortcuts, text editing, Space/Tab (focus and
    // button activation) and the arrow keys (focused sliders) are left alone. Only reached when the piano
    // window is key and no popover or menu is open (see keysSuspended).
    private func swallowsUnmapped(_ event: NSEvent) -> Bool {
        if event.type != .keyDown { return false }
        if !event.modifierFlags.intersection([.command, .control, .option]).isEmpty { return false }
        if NSApp.keyWindow?.firstResponder is NSText { return false }
        switch event.keyCode {
        case 48, 49, 123, 124, 125, 126: return false
        default: return true
        }
    }

    private func startKeyboardCapture() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
            guard let self = self else { return event }
            if self.keysSuspended() { return event }
            let code = event.keyCode
            if !self.isActiveKey(code) {
                return self.swallowsUnmapped(event) ? nil : event
            }
            if event.type == .keyDown {
                if !event.modifierFlags.intersection([.command, .control]).isEmpty { return event }
                if event.isARepeat {
                    if code == KeyMap.velocityDown { self.changeVelocity(-self.settings.velocityStep) }
                    if code == KeyMap.velocityUp { self.changeVelocity(self.settings.velocityStep) }
                    return nil
                }
                self.log("monitor keyDown " + String(code))
                self.handleKeyDown(code)
            } else {
                self.log("monitor keyUp " + String(code))
                self.handleKeyUp(code)
            }
            return nil
        }
    }

    // Tracks mouse buttons pressed inside the app (local monitors only see events delivered to its windows)
    // and releases the computer-key notes when the piano window stops being key.
    private func startFocusWatch() {
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .leftMouseUp, .rightMouseUp, .otherMouseUp]) { [weak self] event in
            switch event.type {
            case .leftMouseDown, .rightMouseDown, .otherMouseDown: self?.mouseDownInApp = true
            default: if NSEvent.pressedMouseButtons == 0 { self?.mouseDownInApp = false }
            }
            return event
        }
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { [weak self] note in
            guard let window = note.object as? NSWindow, window.title == "macPiano" else { return }
            self?.releaseComputerKeys()
        }
    }

    // Releases every note and key function started from the computer keyboard (notes, sustain key, bend keys).
    func releaseComputerKeys() {
        if !downKeys.isEmpty { log("release computer keys (window resigned key)") }
        for code in Array(downKeys) { handleKeyUp(code) }
        downKeys.removeAll()
        polledDown.removeAll()
    }

    private func startKeyPolling() {
        let timer = Timer(timeInterval: 1.0 / 100.0, repeats: true) { [weak self] _ in self?.pollKeys() }
        RunLoop.main.add(timer, forMode: .common)
        keyPollTimer = timer
    }

    // A release is only taken from polling for keys that polling has already seen as down, so if the
    // system ever refuses to report key state, polling does nothing and the event monitor still works.
    private func pollKeys() {
        if NSEvent.pressedMouseButtons == 0 { mouseDownInApp = false }
        let suspended = keysSuspended()
        let flags = CGEventSource.flagsState(.combinedSessionState)
        let modifiersDown = flags.contains(.maskCommand) || flags.contains(.maskControl)
        let mayStart = KeyInputPolicy.pollMayStart(suspended: suspended, mouseHeldInApp: mouseDownInApp, modifiersDown: modifiersDown)
        for code in KeyMap.tracked {
            if !isActiveKey(code) { continue }
            let down = CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(code))
            if down {
                if !downKeys.contains(code) {
                    if !mayStart { continue }
                    log("poll keyDown " + String(code))
                    handleKeyDown(code)
                }
                polledDown.insert(code)
            } else if downKeys.contains(code) && polledDown.contains(code) {
                log("poll keyUp " + String(code))
                handleKeyUp(code)
            }
        }
    }

    private func handleKeyDown(_ code: UInt16) {
        if downKeys.contains(code) { return }
        downKeys.insert(code)
        if KeyMap.notes[code] != nil {
            // With a scale on, black-key letters are silent. The note is stored per key, so a later release
            // is correct even if the scale or octave changed while the key was held.
            guard let offset = KeyMap.offset(for: code, scale: scale) else { return }
            let note = baseNote + offset
            if note < 0 || note > 127 { return }
            heldKeys[code] = note
            noteOn(note)
            return
        }
        switch code {
        case KeyMap.octaveDown:
            shiftOctave(-1)
        case KeyMap.octaveUp:
            shiftOctave(1)
        case KeyMap.velocityDown:
            changeVelocity(-settings.velocityStep)
        case KeyMap.velocityUp:
            changeVelocity(settings.velocityStep)
        case KeyMap.bendDown:
            setBendTarget(-1)
        case KeyMap.bendUp:
            setBendTarget(1)
        case KeyMap.sustain, KeyMap.sustainAlt:
            pedal.setSpace(true)
        default:
            break
        }
    }

    private func handleKeyUp(_ code: UInt16) {
        if !downKeys.contains(code) { return }
        downKeys.remove(code)
        polledDown.remove(code)
        if let note = heldKeys.removeValue(forKey: code) {
            noteOff(note)
            return
        }
        switch code {
        case KeyMap.sustain, KeyMap.sustainAlt:
            pedal.setSpace(false)
        case KeyMap.bendDown, KeyMap.bendUp:
            setBendTarget(0)
        default:
            break
        }
    }

    // MARK: MIDI input

    private func setupMIDI() {
        MIDIClientCreateWithBlock("macPiano" as CFString, &midiClient) { [weak self] notification in
            let id = notification.pointee.messageID
            if id == .msgSetupChanged || id == .msgObjectAdded || id == .msgObjectRemoved {
                DispatchQueue.main.async { self?.connectMIDISources() }
            }
        }
        MIDIInputPortCreateWithProtocol(midiClient, "Input" as CFString, ._1_0, &midiPort) { [weak self] eventList, _ in
            self?.handleEventList(eventList)
        }
        connectMIDISources()
    }

    private func connectMIDISources() {
        var all: [MIDIInputInfo] = []
        var active: [String] = []
        let disabled = settings.midiDisabled
        let count = MIDIGetNumberOfSources()
        for i in 0..<count {
            let source = MIDIGetSource(i)
            var uid: Int32 = 0
            MIDIObjectGetIntegerProperty(source, kMIDIPropertyUniqueID, &uid)
            var cfName: Unmanaged<CFString>?
            MIDIObjectGetStringProperty(source, kMIDIPropertyDisplayName, &cfName)
            var name = "MIDI source"
            if let n = cfName?.takeRetainedValue() { name = n as String }
            all.append(MIDIInputInfo(id: Int(uid), name: name))
            if disabled.contains(Int(uid)) {
                MIDIPortDisconnectSource(midiPort, source)
            } else {
                MIDIPortConnectSource(midiPort, source, nil)
                active.append(name)
            }
        }
        midiDevices = all
        midiSources = active
    }

    private func handleEventList(_ list: UnsafePointer<MIDIEventList>) {
        var messages: [[UInt8]] = []
        for packetPtr in list.unsafeSequence() {
            let packet = packetPtr.pointee
            let wordCount = Int(packet.wordCount)
            let words: [UInt32] = withUnsafeBytes(of: packet.words) { raw in
                Array(raw.bindMemory(to: UInt32.self).prefix(wordCount))
            }
            var i = 0
            while i < words.count {
                let w = words[i]
                let type = Int(w >> 28)
                if type == 2 {
                    messages.append([UInt8((w >> 16) & 0xFF), UInt8((w >> 8) & 0x7F), UInt8(w & 0x7F)])
                }
                i += PianoEngine.umpWords[type]
            }
        }
        if messages.isEmpty { return }
        DispatchQueue.main.async { [weak self] in
            for m in messages { self?.handleMIDI(m[0], m[1], m[2]) }
        }
    }

    private func handleMIDI(_ status: UInt8, _ d1: UInt8, _ d2: UInt8) {
        if status < 0xF0 && settings.midiChannel != 0 && Int(status & 0x0F) != settings.midiChannel - 1 { return }
        if (status & 0xF0) == 0xC0 && settings.ignoreProgramChange { return }
        switch status & 0xF0 {
        case 0x90:
            if d2 > 0 { noteOn(Int(d1), velocity: Int(d2)) } else { noteOff(Int(d1)) }
        case 0x80:
            noteOff(Int(d1))
        case 0xE0:
            bendTarget = nil
            applyRawBend(Int(d1) | (Int(d2) << 7))
        case 0xB0:
            if d1 == 64 {
                pedal.midi = d2 >= 64
            } else if d1 == 123 || d1 == 120 {
                panic()
            } else {
                sampler.sendController(d1, withValue: d2, onChannel: 0)
            }
        case 0xC0:
            selectProgramNumber(Int(d1))
        default:
            break
        }
    }
}

