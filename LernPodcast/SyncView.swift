import SwiftUI

struct SyncView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var library = library
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    Text("Vom Mac laden")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    IconButton(symbol: "xmark", size: 15, frame: 36) { dismiss() }
                        .background(Circle().fill(Theme.surface))
                        .accessibilityLabel("Schließen")
                }

                VStack(alignment: .leading, spacing: 12) {
                    step(1, "Am Mac den Podcast-Vertoner öffnen und oben auf „iPhone“ tippen.")
                    step(2, "Den Schalter einschalten. Darunter steht eine Adresse wie http://192.168.178.20:47822.")
                    step(3, "Diese Adresse hier eintragen. iPhone und Mac müssen im selben WLAN sein.")
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Adresse vom Mac")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                    TextField("192.168.178.20:47822", text: $library.server)
                        .font(.system(size: 17).monospaced())
                        .foregroundStyle(Theme.ink)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .focused($focused)
                        .onSubmit(start)
                        .padding(.horizontal, 16)
                        .frame(height: 50)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surface))
                }

                Button(action: start) {
                    HStack(spacing: 8) {
                        if library.syncing {
                            ProgressView().tint(Theme.onAccent)
                        }
                        Text(library.syncing ? "Lädt …" : "Synchronisieren")
                    }
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.onAccent)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.accent))
                }
                .buttonStyle(PressableStyle())
                .disabled(library.syncing)

                if library.syncing || library.syncStatus != nil {
                    VStack(alignment: .leading, spacing: 10) {
                        if library.syncing {
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Theme.line)
                                    Capsule().fill(Theme.accent).frame(width: geo.size.width * library.syncProgress)
                                }
                            }
                            .frame(height: 6)
                            .animation(.linear(duration: 0.2), value: library.syncProgress)
                        }
                        if let status = library.syncStatus {
                            Text(status)
                                .font(.system(size: 15))
                                .foregroundStyle(Theme.ink)
                        }
                    }
                }

                if let error = library.syncError {
                    Text(error)
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.danger)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.danger.opacity(0.1)))
                }

                if !rows.isEmpty {
                    podcastList
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Danach brauchst du den Mac nicht mehr. Die Kapitel liegen auf dem iPhone und laufen offline. Synchronisieren holt alle Versionen vom Mac und lädt nur, was fehlt oder sich wirklich geändert hat. Mit „Neu laden“ holst du eine Version komplett neu, etwa wenn etwas nicht stimmt. Erstellt und verwaltet wird alles am Mac.")
                    if let last = library.lastSync {
                        Text("Zuletzt synchronisiert: \(last.formatted(date: .abbreviated, time: .shortened))")
                    }
                }
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.bg)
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

    private var podcastList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Versionen")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.muted)
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, row in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(row.title)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Theme.ink)
                            Text(!row.local ? "\(row.detail) · wird beim Synchronisieren geladen" : (row.onMac ? "\(row.detail) · auf dem iPhone" : "\(row.detail) · nur noch auf dem iPhone"))
                                .font(.system(size: 13))
                                .foregroundStyle(Theme.muted)
                        }
                        Spacer(minLength: 0)
                        if row.local && row.onMac && !library.remote.isEmpty {
                            Button {
                                Task { await library.reload(row.id) }
                            } label: {
                                HStack(spacing: 6) {
                                    if library.reloading == row.id {
                                        ProgressView().controlSize(.small).tint(Theme.ink)
                                    } else {
                                        Image(systemName: "arrow.clockwise")
                                            .font(.system(size: 13, weight: .bold))
                                    }
                                    Text("Neu laden")
                                        .font(.system(size: 14, weight: .semibold))
                                }
                                .foregroundStyle(Theme.ink)
                                .padding(.horizontal, 12)
                                .frame(height: 34)
                                .background(Capsule().fill(Theme.bg))
                            }
                            .buttonStyle(PressableStyle())
                            .disabled(library.syncing)
                            .opacity(library.syncing && library.reloading != row.id ? 0.4 : 1)
                            .accessibilityLabel("\(row.title) komplett neu laden")
                        } else {
                            Image(systemName: row.local ? "checkmark.circle.fill" : "circle.dashed")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(row.local ? Theme.accent : Theme.muted)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    if i + 1 < rows.count {
                        Rectangle().fill(Theme.line).frame(height: 1).padding(.leading, 16)
                    }
                }
            }
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surface))
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.accent)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Theme.accent.opacity(0.14)))
            Text(text)
                .font(.system(size: 15))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func start() {
        focused = false
        Task { await library.refresh() }
    }
}
