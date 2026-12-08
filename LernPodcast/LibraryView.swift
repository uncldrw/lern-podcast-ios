import SwiftUI

enum Route: Hashable {
    case player
}

struct LibraryView: View {
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @State private var path: [Route] = []
    @State private var showSync = false
    @State private var highlighted: String?
    @AppStorage("collapsed") private var collapsedRaw = ""

    private var collapsed: Set<String> {
        Set(collapsedRaw.split(separator: "\n").map(String.init))
    }

    private func expanded(_ id: String) -> Binding<Bool> {
        Binding(
            get: { !collapsed.contains(id) },
            set: { open in
                var c = collapsed
                if open { c.remove(id) } else { c.insert(id) }
                collapsedRaw = c.sorted().joined(separator: "\n")
            }
        )
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { proxy in
                Group {
                    if library.podcasts.isEmpty {
                        empty
                    } else {
                        list
                    }
                }
                .navigationTitle("Lern-Podcast")
                .toolbar {
                    if player.current != nil {
                        ToolbarItem(placement: .topBarLeading) {
                            Button { reveal(proxy) } label: {
                                Image(systemName: "scope")
                            }
                            .accessibilityLabel("Zum aktuellen Kapitel springen")
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showSync = true } label: {
                            Image(systemName: "arrow.triangle.2.circlepath")
                        }
                        .accessibilityLabel("Vom Mac synchronisieren")
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    if player.current != nil {
                        MiniPlayer { path = [.player] }
                            .padding(.horizontal, 10)
                            .padding(.bottom, 4)
                    }
                }
                .navigationDestination(for: Route.self) { _ in
                    PlayerView()
                }
            }
        }
        .sheet(isPresented: $showSync) {
            SyncView()
        }
        .onAppear {
            if library.podcasts.isEmpty { showSync = true }
        }
    }

    private var list: some View {
        List {
            ForEach(library.podcasts) { p in
                Section(isExpanded: expanded(p.id)) {
                    ForEach(Array(p.chapters.enumerated()), id: \.element.id) { i, ch in
                        ChapterRow(
                            number: i + 1,
                            chapter: ch,
                            active: player.current?.id == ch.id,
                            playing: player.isPlaying && player.current?.id == ch.id
                        ) {
                            if player.current?.id == ch.id {
                                if !player.isPlaying { player.play() }
                            } else {
                                player.load(ch, autoplay: true)
                            }
                            path = [.player]
                        }
                        .id(ch.id)
                        .listRowBackground(highlighted == ch.id ? Theme.accent.opacity(0.15) : nil)
                    }
                } header: {
                    HStack(alignment: .firstTextBaseline) {
                        Text(p.title)
                        Spacer()
                        Text("\(p.chapters.count) Kap. · \(Int((p.duration / 60).rounded())) Min.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .textCase(nil)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .contentMargins(.bottom, 8, for: .scrollContent)
    }

    private var empty: some View {
        ContentUnavailableView {
            Label("Noch keine Kapitel", systemImage: "headphones")
        } description: {
            Text("Lade die vertonten Kapitel einmal vom Mac. Danach läuft alles offline.")
        } actions: {
            Button("Vom Mac laden") { showSync = true }
                .buttonStyle(.borderedProminent)
        }
    }

    private func reveal(_ proxy: ScrollViewProxy) {
        guard let ch = player.current else { return }
        expanded(ch.podcast).wrappedValue = true
        Task {
            try? await Task.sleep(for: .milliseconds(60))
            withAnimation(.snappy) { proxy.scrollTo(ch.id, anchor: .center) }
            highlighted = ch.id
            try? await Task.sleep(for: .seconds(1.2))
            withAnimation(.easeOut(duration: 0.5)) { highlighted = nil }
        }
    }
}

struct ChapterRow: View {
    @Environment(Library.self) private var library
    let number: Int
    let chapter: Chapter
    let active: Bool
    let playing: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    if playing {
                        Image(systemName: "waveform")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                            .symbolEffect(.variableColor.iterative, isActive: true)
                    } else if library.finished.contains(chapter.id) && !active {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 17))
                            .foregroundStyle(Theme.accent)
                    } else {
                        Text("\(number)")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(active ? Theme.accent : .secondary)
                    }
                }
                .frame(width: 26)
                VStack(alignment: .leading, spacing: 4) {
                    Text(chapter.title)
                        .font(.body.weight(active ? .semibold : .regular))
                        .foregroundStyle(active ? Theme.accent : Theme.ink)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                    HStack(spacing: 8) {
                        Text(detail)
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(.secondary)
                        if progress > 0 && progress < 1 {
                            ProgressView(value: progress)
                                .tint(Theme.accent)
                                .frame(width: 50)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var progress: Double { library.progress(chapter) }

    private var detail: String {
        let total = formatTime(chapter.duration)
        if library.finished.contains(chapter.id) { return "\(total) · gehört" }
        let pos = library.positions[chapter.id] ?? 0
        if pos > 1 { return "noch \(formatTime(chapter.duration - pos)) von \(total)" }
        return total
    }
}

struct MiniPlayer: View {
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    let open: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(player.current?.title ?? "")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Text(library.podcast(player.current?.podcast)?.title ?? "")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 14)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Player öffnen")
            mini("gobackward.15", "15 Sekunden zurück") { player.skip(-15) }
            mini(player.isPlaying ? "pause.fill" : "play.fill", player.isPlaying ? "Pause" : "Abspielen", size: 22) { player.toggle() }
            mini("goforward.15", "15 Sekunden vor") { player.skip(15) }
            mini("forward.end.fill", "Nächstes Kapitel", disabled: !player.hasNext) { player.next() }
                .padding(.trailing, 6)
        }
        .frame(height: 60)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(alignment: .bottom) {
            GeometryReader { geo in
                Capsule()
                    .fill(Theme.accent)
                    .frame(width: player.duration > 0 ? geo.size.width * min(1, player.time / player.duration) : 0, height: 2)
            }
            .frame(height: 2)
            .padding(.horizontal, 16)
            .padding(.bottom, 1)
        }
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onTapGesture(perform: open)
    }

    private func mini(_ symbol: String, _ label: String, size: CGFloat = 18, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: 42, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .disabled(disabled)
        .opacity(disabled ? 0.3 : 1)
        .accessibilityLabel(label)
    }
}
