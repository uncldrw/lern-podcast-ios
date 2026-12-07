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

                VStack(alignment: .leading, spacing: 6) {
                    Text("Danach brauchst du den Mac nicht mehr. Die Kapitel liegen auf dem iPhone und laufen offline. Synchronisiere nur erneut, wenn am Mac neue Kapitel vertont wurden; schon geladene werden dann übersprungen.")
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
        .onChange(of: library.syncing) { was, now in
            if was && !now && library.syncError == nil && !library.chapters.isEmpty {
                Task {
                    try? await Task.sleep(for: .seconds(1.2))
                    dismiss()
                }
            }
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
        Task { await library.sync() }
    }
}
