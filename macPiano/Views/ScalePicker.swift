import SwiftUI

// Scale chooser: same look as InstrumentPicker. Off first, then Major and Minor, then an Advanced group that folds away.
struct ScalePicker: View {
    @ObservedObject var piano: PianoEngine
    @State private var open = false
    @State private var query = ""
    @State private var advancedOpen = false
    @FocusState private var searchFocused: Bool

    private var current: Scale? { return piano.scale }

    private var currentTitle: String {
        return current?.name ?? "Scale"   // placeholder while Off; the list item for Off reads OFF
    }

    // "of" / "off" find the OFF row (it is not a scale, so Scale.matches never sees it)
    private var offMatches: Bool {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return q.count >= 2 && "off".hasPrefix(q)
    }

    private var searching: Bool {
        return !query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var results: [Scale] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return Scale.all.filter { $0.matches(q) }
    }

    private func choose(_ id: String) {
        piano.settings.scaleID = id
        open = false
    }

    private func row(_ s: Scale) -> some View {
        PresetRow(title: s.name, selected: s.id == piano.settings.scaleID, action: { choose(s.id) })
    }

    private func header(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundColor(.secondary)
            .padding(.top, 12)
            .padding(.bottom, 4)
            .padding(.horizontal, 8)
    }

    private var popoverContent: some View {
        VStack(spacing: 8) {
            TextField("Search scales", text: $query)
                .textFieldStyle(.roundedBorder)
                .focused($searchFocused)
                .onSubmit {
                    if searching {
                        if offMatches { choose("") } else if let first = results.first { choose(first.id) }
                    }
                }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if searching {
                        if offMatches { PresetRow(title: "OFF", selected: current == nil, action: { choose("") }) }
                        ForEach(results) { s in row(s) }
                    } else {
                        PresetRow(title: "OFF", selected: current == nil, action: { choose("") })
                        header(ScaleGroup.major.rawValue)
                        ForEach(Scale.scales(in: .major)) { s in row(s) }
                        header(ScaleGroup.minor.rawValue)
                        ForEach(Scale.scales(in: .minor)) { s in row(s) }
                        DisclosureGroup(isExpanded: $advancedOpen) {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(Scale.scales(in: .advanced)) { s in row(s) }
                            }
                        } label: {
                            Text(ScaleGroup.advanced.rawValue)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.secondary)
                        }
                        .padding(.top, 12)
                        .padding(.horizontal, 8)
                    }
                }
            }
            if searching && results.isEmpty && !offMatches {
                Text("No matches").foregroundColor(.secondary)
            }
        }
        .padding(12)
        .frame(width: 300, height: 420)
        .onAppear {
            query = ""
            advancedOpen = current?.group == .advanced
            DispatchQueue.main.async { searchFocused = true }
        }
    }

    var body: some View {
        Button { open.toggle() } label: {
            Text(currentTitle)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: 150)
        }
        .accessibilityLabel("Choose scale")
        .accessibilityValue(current?.name ?? "Off")
        .popover(isPresented: $open, arrowEdge: .bottom) { popoverContent }
        .onChange(of: open) { _, isOpen in
            piano.keysBlocked = isOpen
        }
    }
}
