import SwiftUI

struct SyncView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var library = library
        NavigationStack {
            Form {
                Section {
                    step(1, "Am Mac den Podcast-Vertoner öffnen und oben auf „iPhone“ tippen.")
                    step(2, "Den Schalter einschalten. Darunter steht eine Adresse wie http://192.168.178.20:47822.")
                    step(3, "Diese Adresse hier eintragen. iPhone und Mac müssen im selben WLAN sein.")
                }

                Section {
                    TextField("192.168.178.20:47822", text: $library.server)
                        .font(.body.monospaced())
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .focused($focused)
                        .onSubmit(start)
                    Button(action: start) {
                        HStack {
                            Text(library.syncing && library.reloading == nil ? "Lädt …" : "Synchronisieren")
                                .fontWeight(.semibold)
                            Spacer()
                            if library.syncing && library.reloading == nil {
                                ProgressView()
                            } else {
                                Image(systemName: "arrow.down.circle.fill")
                                    .font(.title3)
                            }
                        }
                    }
                    .disabled(library.syncing)
                } header: {
                    Text("Adresse vom Mac")
                } footer: {
                    status
                }

                if !rows.isEmpty {
                    Section {
                        ForEach(rows) { row in
                            versionRow(row)
                        }
                    } header: {
                        Text("Versionen")
                    } footer: {
                        Text("Synchronisieren lädt nur, was fehlt oder sich wirklich geändert hat. „Neu laden“ holt eine Version komplett neu. Erstellt und verwaltet wird alles am Mac.")
                    }
                }

                if let error = library.syncError {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(Theme.danger)
                    }
                }

                if let last = library.lastSync {
                    Section {
                        LabeledContent("Zuletzt synchronisiert", value: last.formatted(date: .abbreviated, time: .shortened))
                    }
                }
            }
            .navigationTitle("Vom Mac laden")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private var status: some View {
        if library.syncing {
            VStack(alignment: .leading, spacing: 6) {
                ProgressView(value: library.syncProgress)
                    .tint(Theme.accent)
                    .animation(.linear(duration: 0.2), value: library.syncProgress)
                if let s = library.syncStatus { Text(s) }
            }
            .padding(.top, 4)
        } else if let s = library.syncStatus {
            Text(s)
        }
    }

    private struct Row: Identifiable {
        let id: String
        let title: String
        let detail: String
        let local: Bool
        let onMac: Bool
    }

    private var rows: [Row] {
        var out: [Row] = []
        for r in library.remote {
            let l = library.podcast(r.id)
            out.append(Row(id: r.id, title: r.title, detail: "\(r.playable.count) Kapitel · \(Int((r.duration / 60).rounded())) Min.", local: l != nil, onMac: true))
        }
        for p in library.podcasts where !out.contains(where: { $0.id == p.id }) {
            out.append(Row(id: p.id, title: p.title, detail: "\(p.chapters.count) Kapitel · \(Int((p.duration / 60).rounded())) Min.", local: true, onMac: library.remote.isEmpty))
        }
        return out
    }

    private func versionRow(_ row: Row) -> some View {
        HStack(spacing: 12) {
            Image(systemName: row.local ? "checkmark.circle.fill" : "circle.dashed")
                .font(.title3)
                .foregroundStyle(row.local ? Theme.accent : Color.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title)
                Text(!row.local ? "\(row.detail) · wird beim Synchronisieren geladen" : (row.onMac ? row.detail : "\(row.detail) · nur noch auf dem iPhone"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if row.local && row.onMac && !library.remote.isEmpty {
                if library.reloading == row.id {
                    ProgressView()
                } else {
                    Button("Neu laden") {
                        Task { await library.reload(row.id) }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(library.syncing)
                    .accessibilityLabel("\(row.title) komplett neu laden")
                }
            }
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Theme.accent)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Theme.accent.opacity(0.14)))
            Text(text)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func start() {
        focused = false
        Task { await library.refresh() }
    }
}
