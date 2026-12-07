import SwiftUI

struct LibraryView: View {
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @State private var showPlayer = false
    @State private var showSync = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                header
                if library.chapters.isEmpty {
                    empty
                } else {
                    list
                }
            }
            if player.current != nil {
                MiniPlayer { showPlayer = true }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            }
        }
        .fullScreenCover(isPresented: $showPlayer) {
            PlayerView()
        }
        .sheet(isPresented: $showSync) {
            SyncView()
                .presentationDetents([.large])
                .presentationBackground(Theme.bg)
        }
        .onAppear {
            if library.chapters.isEmpty { showSync = true }
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Lern-Podcast")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Text(subtitle)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            Button { showSync = true } label: {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(Theme.surface))
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Vom Mac synchronisieren")
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 14)
    }

    private var subtitle: String {
        let n = library.chapters.count
        let total = library.chapters.reduce(0) { $0 + $1.duration }
        guard n > 0 else { return "LF1 Mediengestaltung · noch leer" }
        return "LF1 Mediengestaltung · \(n) Kapitel · \(Int((total / 60).rounded())) Min."
    }

    private var empty: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "headphones")
                .font(.system(size: 44, weight: .regular))
                .foregroundStyle(Theme.muted)
            Text("Noch keine Kapitel")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Theme.ink)
            Text("Lade die vertonten Kapitel einmal vom Mac. Danach läuft alles offline.")
                .font(.system(size: 15))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Button { showSync = true } label: {
                Text("Vom Mac laden")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 22)
                    .frame(height: 46)
                    .background(Capsule().fill(Theme.accent))
            }
            .buttonStyle(PressableStyle())
            .padding(.top, 6)
            Spacer()
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var list: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(library.chapters.enumerated()), id: \.element.id) { i, ch in
                    ChapterRow(number: i + 1, chapter: ch, active: player.current?.id == ch.id, playing: player.isPlaying && player.current?.id == ch.id) {
                        if player.current?.id == ch.id {
                            if !player.isPlaying { player.play() }
                        } else {
                            player.load(ch, autoplay: true)
                        }
                        showPlayer = true
                    }
                    if i + 1 < library.chapters.count {
                        Rectangle().fill(Theme.line).frame(height: 1).padding(.leading, 70)
                    }
                }
            }
            .padding(.bottom, player.current != nil ? 100 : 24)
        }
        .scrollIndicators(.hidden)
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
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(active ? Theme.accent : Theme.surface)
                    if playing {
                        Image(systemName: "waveform")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Theme.onAccent)
                    } else if library.finished.contains(chapter.id) && !active {
                        Image(systemName: "checkmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Theme.accent)
                    } else {
                        Text("\(number)")
                            .font(.system(size: 15, weight: .semibold).monospacedDigit())
                            .foregroundStyle(active ? Theme.onAccent : Theme.ink)
                    }
                }
                .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 6) {
                    Text(chapter.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(active ? Theme.accent : Theme.ink)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                    HStack(spacing: 10) {
                        Text(detail)
                            .font(.system(size: 13).monospacedDigit())
                            .foregroundStyle(Theme.muted)
                        if progress > 0 && progress < 1 {
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Theme.line)
                                    Capsule().fill(Theme.accent).frame(width: geo.size.width * progress)
                                }
                            }
                            .frame(width: 60, height: 4)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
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
        HStack(spacing: 12) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(player.current?.title ?? "")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.line)
                            Capsule().fill(Theme.accent)
                                .frame(width: player.duration > 0 ? geo.size.width * min(1, player.time / player.duration) : 0)
                        }
                    }
                    .frame(height: 3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            IconButton(symbol: "gobackward.15", size: 19, frame: 40) { player.skip(-15) }
            PlayButton(playing: player.isPlaying, diameter: 44) { player.toggle() }
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.surface))
    }
}
