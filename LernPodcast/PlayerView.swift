import SwiftUI

struct PlayerView: View {
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lyricsSize") private var fontSize: Double = 26

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                top
                if let lyrics = player.lyrics {
                    LyricsView(lyrics: lyrics, position: player.position, fontSize: fontSize) { player.seek(to: $0) }
                } else {
                    noLyrics
                }
                controls
            }
        }
        .gesture(
            DragGesture(minimumDistance: 40)
                .onEnded { g in
                    if g.translation.height > 140 && abs(g.translation.width) < 80 && g.startLocation.y < 140 { dismiss() }
                }
        )
    }

    private var top: some View {
        HStack(spacing: 8) {
            IconButton(symbol: "chevron.down", size: 18, frame: 40) { dismiss() }
                .accessibilityLabel("Schließen")
            VStack(spacing: 2) {
                Text(player.current?.title ?? "")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                if let i = player.index {
                    Text("Kapitel \(i + 1) von \(library.chapters.count)")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.muted)
                }
            }
            .frame(maxWidth: .infinity)
            HStack(spacing: 0) {
                sizeButton("textformat.size.smaller", -2)
                Rectangle().fill(Theme.line).frame(width: 1, height: 18)
                sizeButton("textformat.size.larger", 2)
            }
            .background(Capsule().fill(Theme.surface))
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    private func sizeButton(_ symbol: String, _ delta: Double) -> some View {
        Button {
            fontSize = min(44, max(16, fontSize + delta))
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: 40, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(delta > 0 ? "Schrift größer" : "Schrift kleiner")
    }

    private var noLyrics: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "text.alignleft")
                .font(.system(size: 34))
                .foregroundStyle(Theme.muted)
            Text("Kein Manuskript mit Zeitmarken")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.ink)
            Text("Am Mac das Kapitel einmal neu vertonen und danach erneut synchronisieren.")
                .font(.system(size: 14))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var controls: some View {
        VStack(spacing: 14) {
            VStack(spacing: 2) {
                FlatSlider(value: player.time, range: 0...max(1, player.duration)) { t, ending in
                    player.scrub(to: t, ending: ending)
                }
                HStack {
                    Text(formatTime(player.time))
                    Spacer()
                    Text("−" + formatTime(max(0, player.duration - player.time)))
                }
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.muted)
            }
            HStack(spacing: 0) {
                IconButton(symbol: "backward.end.fill", size: 20, disabled: !player.hasPrevious) { player.previous() }
                    .accessibilityLabel("Vorheriges Kapitel")
                Spacer(minLength: 0)
                IconButton(symbol: "gobackward.15", size: 23) { player.skip(-15) }
                    .accessibilityLabel("15 Sekunden zurück")
                Spacer(minLength: 0)
                IconButton(symbol: "gobackward.5", size: 23) { player.skip(-5) }
                    .accessibilityLabel("5 Sekunden zurück")
                Spacer(minLength: 0)
                PlayButton(playing: player.isPlaying) { player.toggle() }
                Spacer(minLength: 0)
                IconButton(symbol: "goforward.5", size: 23) { player.skip(5) }
                    .accessibilityLabel("5 Sekunden vor")
                Spacer(minLength: 0)
                IconButton(symbol: "goforward.15", size: 23) { player.skip(15) }
                    .accessibilityLabel("15 Sekunden vor")
                Spacer(minLength: 0)
                IconButton(symbol: "forward.end.fill", size: 20, disabled: !player.hasNext) { player.next() }
                    .accessibilityLabel("Nächstes Kapitel")
            }
            speed
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private var speed: some View {
        HStack(spacing: 12) {
            Image(systemName: "tortoise.fill")
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
            FlatSlider(value: Double(player.rate), range: 0.5...2.5, height: 4) { v, _ in
                player.rate = Float((v * 20).rounded() / 20)
            }
            Image(systemName: "hare.fill")
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
            Button {
                player.rate = 1
            } label: {
                Text(formatRate(player.rate))
                    .font(.system(size: 14, weight: .semibold).monospacedDigit())
                    .foregroundStyle(player.rate == 1 ? Theme.ink : Theme.accent)
                    .frame(width: 64, height: 32)
                    .background(Capsule().fill(Theme.surface))
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Tempo \(formatRate(player.rate)), tippen setzt auf 1× zurück")
        }
    }
}

struct LyricsView: View {
    let lyrics: Lyrics
    let position: Position?
    let fontSize: Double
    let seek: (Double) -> Void
    @State private var holdUntil = Date.distantPast

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: fontSize * 0.75) {
                    Color.clear.frame(height: 120)
                    ForEach(lyrics.turns) { turn in
                        TurnView(turn: turn, active: position?.turn == turn.id, segment: position?.turn == turn.id ? position?.segment : nil, fontSize: fontSize)
                            .id(turn.id)
                            .onTapGesture {
                                holdUntil = .distantPast
                                seek(turn.start)
                            }
                    }
                    Color.clear.frame(height: 360)
                }
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .mask(
                LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: 0.07),
                    .init(color: .black, location: 0.88),
                    .init(color: .clear, location: 1)
                ], startPoint: .top, endPoint: .bottom)
            )
            .onScrollPhaseChange { _, phase in
                if phase == .interacting || phase == .decelerating || phase == .tracking {
                    holdUntil = Date().addingTimeInterval(4)
                }
            }
            .onAppear {
                if let t = position?.turn { proxy.scrollTo(t, anchor: UnitPoint(x: 0, y: 0.28)) }
            }
            .onChange(of: position?.turn) { _, t in
                guard let t, Date() > holdUntil else { return }
                withAnimation(.spring(duration: 0.6, bounce: 0.1)) {
                    proxy.scrollTo(t, anchor: UnitPoint(x: 0, y: 0.28))
                }
            }
            .onChange(of: fontSize) { _, _ in
                if let t = position?.turn { proxy.scrollTo(t, anchor: UnitPoint(x: 0, y: 0.28)) }
            }
        }
    }
}

struct TurnView: View {
    let turn: Turn
    let active: Bool
    let segment: Int?
    let fontSize: Double

    var body: some View {
        VStack(alignment: .leading, spacing: fontSize * 0.2) {
            if turn.showSpeaker {
                HStack(spacing: 8) {
                    Text(turn.speaker.uppercased())
                        .tracking(1.2)
                    if let style = turn.style {
                        Text(style)
                            .opacity(0.8)
                    }
                }
                .font(.system(size: max(11, fontSize * 0.42), weight: .semibold))
                .foregroundStyle(turn.speaker == "Maya" ? Theme.accent : Theme.muted)
            }
            text
                .font(.system(size: fontSize, weight: .bold))
                .lineSpacing(fontSize * 0.12)
                .fixedSize(horizontal: false, vertical: true)
        }
        .opacity(active ? 1 : 0.28)
        .scaleEffect(active ? 1.0 : 0.985, anchor: .leading)
        .animation(.easeInOut(duration: 0.35), value: active)
        .contentShape(Rectangle())
    }

    private var text: Text {
        turn.segments.reduce(Text(verbatim: "")) { acc, s in
            let dim = active && (segment ?? 0) < s.id
            let piece = Text(verbatim: s.text + " ").foregroundStyle(Theme.ink.opacity(dim ? 0.45 : 1))
            return Text("\(acc)\(piece)")
        }
    }
}
