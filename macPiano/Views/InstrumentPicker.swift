import SwiftUI

struct RecentFont: Identifiable {
    let id: String
    let name: String
}

struct PresetGroup: Identifiable {
    let id: String
    let presets: [Preset]
}

struct PresetRow: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                if selected { Image(systemName: "checkmark") }
            }
            .padding(.vertical, 5)
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(hovering ? 0.1 : 0)))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

// Instrument chooser: a searchable popover, grouped by General MIDI family for Apple GM.
struct InstrumentPicker: View {
    @ObservedObject var piano: PianoEngine
    @State private var open = false
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var currentTitle: String {
        if piano.presetIndex < piano.presets.count { return piano.presets[piano.presetIndex].title }
        return "Instrument"
    }

    private var searching: Bool {
        return !query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var results: [Preset] {
        if !searching { return piano.presets }
        let q = query.trimmingCharacters(in: .whitespaces)
        return piano.presets.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    private var groups: [PresetGroup] {
        if !piano.isBuiltInBank || searching { return [] }
        var out: [PresetGroup] = []
        for f in 0..<PianoEngine.gmFamilies.count {
            let members = piano.presets.filter { $0.program / 8 == f }
            if !members.isEmpty { out.append(PresetGroup(id: PianoEngine.gmFamilies[f], presets: members)) }
        }
        return out
    }

    private func row(_ p: Preset) -> some View {
        PresetRow(title: p.title, selected: p.id == piano.presetIndex, action: {
            piano.selectPreset(p.id)
            open = false
        })
        .id(p.id)
    }

    private var popoverContent: some View {
        VStack(spacing: 8) {
            TextField("Search instruments", text: $query)
                .textFieldStyle(.roundedBorder)
                .focused($searchFocused)
                .onSubmit {
                    if let first = results.first {
                        piano.selectPreset(first.id)
                        open = false
                    }
                }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if groups.isEmpty {
                            ForEach(results) { p in
                                row(p)
                            }
                        } else {
                            ForEach(groups) { g in
                                Text(g.id)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(.secondary)
                                    .padding(.top, 12)
                                    .padding(.bottom, 4)
                                    .padding(.horizontal, 8)
                                ForEach(g.presets) { p in
                                    row(p)
                                }
                            }
                        }
                    }
                }
                .onAppear {
                    DispatchQueue.main.async { proxy.scrollTo(piano.presetIndex, anchor: .center) }
                }
            }
            if results.isEmpty {
                Text("No matches").foregroundColor(.secondary)
            }
        }
        .padding(12)
        .frame(width: 340, height: 420)
        .onAppear {
            query = ""
            DispatchQueue.main.async { searchFocused = true }
        }
    }

    var body: some View {
        Button { open.toggle() } label: {
            HStack {
                Text(currentTitle).lineLimit(1)
            }
            .frame(width: 250)
        }
        .accessibilityLabel("Choose instrument")
        .accessibilityValue(currentTitle)
        .popover(isPresented: $open, arrowEdge: .bottom) { popoverContent }
        .onChange(of: open) { _, isOpen in
            piano.keysBlocked = isOpen
        }
    }
}
