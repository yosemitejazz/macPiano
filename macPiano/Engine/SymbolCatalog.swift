import AppKit

// SF Symbols the experimental "Use an SF Symbol as the logo" flag can show in place of the macPiano logo.
enum SymbolCatalog {
    static let defaultSymbol = "pianokeys"
    // Symbol of the Experimental tab in Settings (U+101714, crossed checkered flags).
    static let experimentalTabSymbol = "flag.checkered.2.crossed"

    struct Category: Identifiable {
        let title: String
        let symbols: [String]
        var id: String { title }
    }

    static let categories: [Category] = [
        Category(title: "Music", symbols: ["pianokeys", "pianokeys.inverse", "music.note", "music.quarternote.3", "music.note.list", "music.mic", "guitars", "tuningfork", "metronome", "headphones", "hifispeaker", "waveform"]),
        Category(title: "Devices", symbols: ["apple.logo", "printer.fill", "laptopcomputer", "desktopcomputer", "keyboard", "computermouse", "iphone", "ipad", "applewatch", "display", "airpods", "tv"]),
        Category(title: "Objects", symbols: ["flag.checkered.2.crossed", "flask", "key", "lock", "bell", "lightbulb", "paintbrush", "pencil", "scissors", "cube", "gift", "bag"]),
        Category(title: "Nature", symbols: ["leaf", "tree", "sun.max", "moon", "snowflake", "flame", "drop", "cloud", "bird", "tortoise", "hare", "fish"]),
        Category(title: "Fun", symbols: ["sparkles", "star", "heart", "party.popper", "balloon", "gamecontroller", "dice", "wand.and.stars", "face.smiling", "crown", "theatermasks", "trophy"]),
    ]

    // True when macOS knows an SF Symbol with this exact name.
    static func isValid(_ name: String) -> Bool {
        !name.isEmpty && NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
    }

    // The typed name (spaces trimmed) when it is a real symbol, else nil.
    static func resolve(_ typed: String) -> String? {
        let name = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        return isValid(name) ? name : nil
    }

    // A saved name that is no longer valid falls back to the default.
    static func effective(_ saved: String?) -> String {
        saved.flatMap(resolve) ?? defaultSymbol
    }
}
