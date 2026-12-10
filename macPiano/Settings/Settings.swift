import SwiftUI
import CoreAudio

struct AudioOutputDevice: Identifiable {
    let id: AudioDeviceID
    let uid: String
    let name: String
}

struct MIDIInputInfo: Identifiable {
    let id: Int
    let name: String
}

// Everything in the Settings window. Each value is saved to UserDefaults as soon as it changes.
final class AppSettings: ObservableObject {
    private let d = UserDefaults.standard

    // Keyboard and pedal
    @Published var defaultVelocity = 100 { didSet { d.set(defaultVelocity, forKey: "s.defaultVelocity") } }
    @Published var velocityStep = 10 { didSet { d.set(velocityStep, forKey: "s.velocityStep") } }
    @Published var bendSpeed = 0.12 { didSet { d.set(bendSpeed, forKey: "s.bendSpeed") } }
    @Published var sustainKey = 0 { didSet { d.set(sustainKey, forKey: "s.sustainKey") } }
    @Published var octaveRange = 4 { didSet { d.set(octaveRange, forKey: "s.octaveRange") } }

    // Tuning
    @Published var transpose = 0 { didSet { d.set(transpose, forKey: "s.transpose") } }
    @Published var accidentals = 0 { didSet { d.set(accidentals, forKey: "s.accidentals") } }   // 0 = flats, 1 = sharps
    @Published var a4 = 440.0 { didSet { d.set(a4, forKey: "s.a4") } }

    // Appearance
    @Published var keyLetters = KeyLetters.both.rawValue { didSet { d.set(keyLetters, forKey: "s.keyLetters") } }   // KeyLetters: 0 off, 1 mouse only, 2 touch only, 3 both (replaces the old on/off s.showKeyLabels)
    @Published var middleC = 3 { didSet { d.set(middleC, forKey: "s.middleC") } }
    @Published var showChord = true { didSet { d.set(showChord, forKey: "s.showChord") } }
    @Published var major7Style = 0 { didSet { d.set(major7Style, forKey: "s.major7Style") } }
    @Published var appearance = 0 { didSet { d.set(appearance, forKey: "s.appearance") } }
    @Published var mouseVelocityByPosition = true { didSet { d.set(mouseVelocityByPosition, forKey: "s.mouseVelocity") } }

    // Audio and MIDI
    @Published var midiChannel = 0 { didSet { d.set(midiChannel, forKey: "s.midiChannel") } }
    @Published var ignoreProgramChange = false { didSet { d.set(ignoreProgramChange, forKey: "s.ignoreProgramChange") } }
    @Published var maxRecents = 10 { didSet { d.set(maxRecents, forKey: "s.maxRecents") } }
    @Published var outputDeviceUID = "" { didSet { d.set(outputDeviceUID, forKey: "s.outputDeviceUID") } }
    @Published var midiDisabled: [Int] = [] { didSet { d.set(midiDisabled, forKey: "s.midiDisabled") } }
    // Touch Mode (macOS 27 direct touch): physically sized keys. touchPrompt: 0 = never asked, 1 = turned on, 2 = "Not Now".
    @Published var touchMode = false { didSet { d.set(touchMode, forKey: "s.touchMode") } }
    @Published var touchKeySize = TouchKeySize.default.rawValue { didSet { d.set(touchKeySize, forKey: "s.touchKeySize") } }   // 0 small, 1 medium, 2 large
    @Published var touchScroll = true { didSet { d.set(touchScroll, forKey: "s.touchScroll") } }   // Touch Mode: scroll lock switch (on = one or two fingers scroll the keyboard)
    @Published var modeSwitch = ModeSwitchPolicy.ask.rawValue { didSet { d.set(modeSwitch, forKey: "s.modeSwitch") } }   // ModeSwitchPolicy: 0 ask, 1 switch automatically, 2 don't switch
    var modeSwitchPolicy: ModeSwitchPolicy { ModeSwitchPolicy(rawValue: modeSwitch) ?? .ask }
    @Published var touchPrompt = 0 { didSet { d.set(touchPrompt, forKey: "s.touchPrompt") } }
    @Published var scaleID = "" { didSet { d.set(scaleID, forKey: "s.scale") } }   // "" = Off

    init() {
        let u = UserDefaults.standard
        if let v = u.object(forKey: "s.defaultVelocity") as? Int { defaultVelocity = v }
        if let v = u.object(forKey: "s.velocityStep") as? Int { velocityStep = v }
        if let v = u.object(forKey: "s.bendSpeed") as? Double { bendSpeed = v }
        if let v = u.object(forKey: "s.sustainKey") as? Int { sustainKey = v }
        if let v = u.object(forKey: "s.octaveRange") as? Int { octaveRange = v }
        if let v = u.object(forKey: "s.transpose") as? Int { transpose = v }
        if let v = u.object(forKey: "s.accidentals") as? Int { accidentals = v == 1 ? 1 : 0 }
        if let v = u.object(forKey: "s.a4") as? Double { a4 = v }
        if let v = u.object(forKey: "s.keyLetters") as? Int, KeyLetters(rawValue: v) != nil {
            keyLetters = v
        } else {
            keyLetters = KeyLetters.migrated(legacyShowLabels: u.object(forKey: "s.showKeyLabels") == nil ? nil : u.bool(forKey: "s.showKeyLabels")).rawValue
            u.set(keyLetters, forKey: "s.keyLetters")
        }
        if let v = u.object(forKey: "s.modeSwitch") as? Int, ModeSwitchPolicy(rawValue: v) != nil { modeSwitch = v }
        if let v = u.object(forKey: "s.middleC") as? Int { middleC = v }
        if u.object(forKey: "s.showChord") != nil { showChord = u.bool(forKey: "s.showChord") }
        if let v = u.object(forKey: "s.major7Style") as? Int { major7Style = v }
        if let v = u.object(forKey: "s.appearance") as? Int { appearance = v }
        if u.object(forKey: "s.mouseVelocity") != nil { mouseVelocityByPosition = u.bool(forKey: "s.mouseVelocity") }
        if let v = u.object(forKey: "s.midiChannel") as? Int { midiChannel = v }
        if u.object(forKey: "s.ignoreProgramChange") != nil { ignoreProgramChange = u.bool(forKey: "s.ignoreProgramChange") }
        if let v = u.object(forKey: "s.maxRecents") as? Int { maxRecents = v }
        if let v = u.string(forKey: "s.outputDeviceUID") { outputDeviceUID = v }
        if let v = u.array(forKey: "s.midiDisabled") as? [Int] { midiDisabled = v }
        if u.object(forKey: "s.touchMode") != nil { touchMode = u.bool(forKey: "s.touchMode") }
        if u.object(forKey: "s.touchScroll") != nil { touchScroll = u.bool(forKey: "s.touchScroll") }
        if let v = u.object(forKey: "s.touchPrompt") as? Int { touchPrompt = v }
        if let v = u.object(forKey: "s.touchKeySize") as? Int, TouchKeySize(rawValue: v) != nil { touchKeySize = v }
        if let v = u.string(forKey: "s.scale"), Scale.find(v) != nil { scaleID = v }
    }
}

struct SettingsView: View {
    @ObservedObject var piano: PianoEngine
    @ObservedObject var settings: AppSettings
    @ObservedObject private var flags = ExperimentalFlags.shared
    @State private var showExperimental = ExperimentalFlags.shared.unlocked
    @State private var settingsWindow: NSWindow?
    @State private var screensChanged = 0   // bumps when displays change so the Touch Mode row re-checks

    var body: some View {
        TabView {
            audioTab.tabItem { Label("Audio & MIDI", systemImage: "speaker.wave.2") }
            keyboardTab.tabItem { Label("Keyboard", systemImage: "keyboard") }
            tuningTab.tabItem { Label("Tuning", systemImage: "tuningfork") }
            appearanceTab.tabItem { Label("Appearance", systemImage: "paintbrush") }
            // Hidden until the About window has been opened once; appears live if Settings is already open.
            if showExperimental {
                experimentalTab.tabItem { Label("Experimental", systemImage: SymbolCatalog.experimentalTabSymbol) }
            }
        }
        .frame(width: 540, height: 440)
        .background(WindowReader { settingsWindow = $0 })
        // Add the Experimental tab only while the Settings window is on screen: a tab added to a window that is
        // closed shows as an empty toolbar square until relaunch. A closed window picks it up when it is shown again.
        .onReceive(flags.$unlocked) { if $0, settingsWindow?.isVisible == true { showExperimental = true } }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
            if let w = note.object as? NSWindow, w === settingsWindow { showExperimental = flags.unlocked }
        }
        .onAppear { piano.refreshOutputDevices() }
    }

    private var audioTab: some View {
        Form {
            Section("Output") {
                Picker("Output device", selection: $settings.outputDeviceUID) {
                    Text("System default").tag("")
                    ForEach(piano.outputDevices) { dev in
                        Text(dev.name).tag(dev.uid)
                    }
                }
            }
            Section("MIDI input") {
                if piano.midiDevices.isEmpty {
                    Text("No MIDI devices found. Plug in a keyboard and it will appear here.")
                        .foregroundColor(.secondary)
                }
                ForEach(piano.midiDevices) { dev in
                    Toggle(dev.name, isOn: Binding(get: { !settings.midiDisabled.contains(dev.id) }, set: { on in
                        var list = settings.midiDisabled.filter { $0 != dev.id }
                        if !on { list.append(dev.id) }
                        settings.midiDisabled = list
                    }))
                }
                Picker("Channel", selection: $settings.midiChannel) {
                    Text("All channels").tag(0)
                    ForEach(1..<17) { ch in
                        Text("Channel " + String(ch)).tag(ch)
                    }
                }
                Toggle("Ignore program change messages", isOn: $settings.ignoreProgramChange)
            }
            Section("Soundfonts") {
                Stepper(value: $settings.maxRecents, in: 3...20) {
                    Text("Remember the last " + String(settings.maxRecents) + " soundfonts")
                }
                Button("Clear recent soundfonts") { piano.clearRecents() }
            }
        }
        .formStyle(.grouped)
    }

    private var keyboardTab: some View {
        Form {
            Section("Velocity") {
                Slider(value: Binding(get: { Double(settings.defaultVelocity) }, set: { settings.defaultVelocity = Int($0.rounded()) }), in: 1...127) {
                    Text("Default velocity: " + String(settings.defaultVelocity))
                }
                Toggle("Mouse velocity follows where you click the key", isOn: $settings.mouseVelocityByPosition)
                Text("Click near the front of a key for louder notes, near the back for softer ones. Off uses the velocity slider.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Stepper(value: $settings.velocityStep, in: 1...30) {
                    Text("C / V change velocity by " + String(settings.velocityStep))
                }
            }
            Section("Pitch bend") {
                Picker("Bend range", selection: Binding(get: { piano.bendRange }, set: { piano.setBendRange($0) })) {
                    Text(PianoEngine.pm + "1 semitone").tag(1)
                    Text(PianoEngine.pm + "2 semitones").tag(2)
                }
                .pickerStyle(.segmented)
                Text("Applies to the slider, the 1 / 2 keys and a MIDI pitch wheel.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Slider(value: $settings.bendSpeed, in: 0.04...0.3) {
                    Text("Bend speed (1 / 2)")
                } minimumValueLabel: {
                    Text("Slow")
                } maximumValueLabel: {
                    Text("Fast")
                }
            }
            Section("Sustain pedal") {
                Picker("Sustain key", selection: $settings.sustainKey) {
                    Text("Space or Tab").tag(0)
                    Text("Space only").tag(1)
                    Text("Tab only").tag(2)
                }
            }
            Section("Octaves") {
                Picker("Octave shift limit", selection: $settings.octaveRange) {
                    ForEach(1..<5) { n in
                        Text(PianoEngine.pm + String(n) + (n == 1 ? " octave" : " octaves")).tag(n)
                    }
                }
            }
            Section("Touch") {
                Toggle("Touch Mode", isOn: Binding(get: { settings.touchMode }, set: { settings.touchMode = $0; settings.touchPrompt = $0 ? 1 : 2 }))
                Picker("When the other input is used", selection: $settings.modeSwitch) {
                    ForEach(ModeSwitchPolicy.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
                }
                Picker("Touch key size", selection: $settings.touchKeySize) {
                    ForEach(TouchKeySize.allCases, id: \.rawValue) { size in
                        Text(size.title + " (" + String(Int(size.whiteMM)) + " mm)").tag(size.rawValue)
                    }
                }
                Text(TouchSupport.isAvailable
                     ? "Bigger keys sized for your fingers, so fewer keys fit. Each finger plays its own note; drag one or two fingers sideways (or scroll on the trackpad) to move along the keyboard, while the Scroll switch is on. The computer keyboard keeps playing. \"When the other input is used\" covers a finger in Mouse Mode and the mouse in Touch Mode."
                     : "Bigger keys sized for fingers. No touch display is connected now (macOS 27, for example an iPad used as a Sidecar display); you can still use the mouse, and scroll sideways to move along the keyboard.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Section("Troubleshooting") {
                Button("Reset Input") { piano.panic() }
                Text("Stops every sounding note, releases the sustain pedal, re-centers pitch bend and clears any held keys. Use it if a note gets stuck. Also in the Help menu (Command-period).")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
        .id(screensChanged)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in screensChanged += 1 }
    }

    private var tuningTab: some View {
        Form {
            Section("Note names") {
                Picker("Accidentals", selection: $settings.accidentals) {
                    Text("Flats (E" + NoteNames.flat + ")").tag(0)
                    Text("Sharps (D" + NoteNames.sharp + ")").tag(1)
                }
                .pickerStyle(.segmented)
                Text("Used for the Key list, the root labels on the scale keyboard and the chord display. Transpose and Key are in the main window.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Section("Reference pitch") {
                Stepper(value: $settings.a4, in: 400...480, step: 0.5) {
                    Text("A4 = " + String(format: "%.1f", settings.a4) + " Hz")
                }
                HStack {
                    Button("415 Baroque") { settings.a4 = 415 }
                    Button("432") { settings.a4 = 432 }
                    Button("440 Standard") { settings.a4 = 440 }
                    Button("442 Orchestral") { settings.a4 = 442 }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var appearanceTab: some View {
        Form {
            Section("Theme") {
                Picker("Appearance", selection: $settings.appearance) {
                    Text("Follow system").tag(0)
                    Text("Light").tag(1)
                    Text("Dark").tag(2)
                }
                .pickerStyle(.segmented)
            }
            Section("Keyboard display") {
                Picker("Computer-key letters on the keys", selection: $settings.keyLetters) {
                    ForEach(KeyLetters.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
                }
                Toggle("Show the chord you are playing", isOn: $settings.showChord)
                Picker("Major 7th symbol", selection: $settings.major7Style) {
                    Text("Triangle: C" + ChordNamer.delta + "7").tag(0)
                    Text("Letters: Cmaj7").tag(1)
                }
                Picker("Middle C is called", selection: $settings.middleC) {
                    Text("C3 (Logic, Yamaha)").tag(3)
                    Text("C4 (scientific pitch)").tag(4)
                }
                .pickerStyle(.segmented)
            }
        }
        .formStyle(.grouped)
    }

    // Experimental feature flags, grouped by category (plain headers). All off by default.
    private var experimentalTab: some View {
        Form {
            Section {
                Text("These features are experimental. They may change or disappear, and they can behave unexpectedly.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            ForEach(FlagCategory.allCases, id: \.rawValue) { category in
                let items = ExperimentalFlag.allCases.filter { $0.category == category }
                if !items.isEmpty {
                    Section {
                        ForEach(items, id: \.rawValue) { flag in
                            VStack(alignment: .leading, spacing: 2) {
                                Toggle(flag.title, isOn: Binding(get: { flags.isOn(flag) }, set: { flags.set(flag, $0) }))
                                    .disabled(!flag.isAvailable)
                                Text(flag.unavailableReason ?? flag.summary)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                if flag == .logoSymbol && flags.isOn(.logoSymbol) { LogoSymbolPicker() }
                            }
                        }
                    } header: {
                        Text(category.title)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

// Hands the hosting NSWindow of a SwiftUI view to a closure.
struct WindowReader: NSViewRepresentable {
    let onWindow: (NSWindow?) -> Void
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        DispatchQueue.main.async { onWindow(v.window) }
        return v
    }
    func updateNSView(_ v: NSView, context: Context) {
        DispatchQueue.main.async { onWindow(v.window) }
    }
}

// Experimental: choose the SF Symbol that replaces the logo: a categorized menu, or any symbol name typed in.
struct LogoSymbolPicker: View {
    @ObservedObject private var flags = ExperimentalFlags.shared
    @State private var typed = ""
    @State private var invalid = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Menu {
                    ForEach(SymbolCatalog.categories) { category in
                        Menu(category.title) {
                            ForEach(category.symbols.filter(SymbolCatalog.isValid), id: \.self) { name in
                                Button { flags.setLogoSymbol(name); typed = ""; invalid = false } label: {
                                    Label(name, systemImage: name)
                                }
                            }
                        }
                    }
                } label: {
                    Label(flags.logoSymbolName, systemImage: flags.logoSymbolName)
                }
                .fixedSize()
                TextField("Symbol name", text: $typed, prompt: Text("Or type a symbol name"))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .onSubmit {
                        if flags.setLogoSymbol(typed) { typed = ""; invalid = false } else { invalid = !typed.isEmpty }
                    }
                    .onChange(of: typed) { _, _ in invalid = false }
            }
            if invalid {
                Text("There is no SF Symbol with that name.").font(.caption).foregroundColor(.secondary)
            }
        }
        .padding(.top, 4)
    }
}
