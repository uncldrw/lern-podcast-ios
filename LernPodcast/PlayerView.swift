import SwiftUI

struct PlayerView: View {
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lyricsStep") private var sizeStep: Int = 2

    static let sizes: [(name: String, points: Double)] = [
        ("Sehr klein", 18), ("Klein", 22), ("Mittel", 26), ("Groß", 31), ("Sehr groß", 37)
    ]

    @State private var showSizes = false

    private var step: Int { min(max(sizeStep, 0), Self.sizes.count - 1) }
    private var fontSize: Double { Self.sizes[step].points }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                top
                if showSizes { sizePicker }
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
            sizeMenu
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    private var sizeMenu: some View {
        Button {
            withAnimation(.easeOut(duration: 0.2)) { showSizes.toggle() }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "textformat.size")
                    .font(.system(size: 14, weight: .semibold))
                HStack(spacing: 3) {
                    ForEach(Self.sizes.indices, id: \.self) { i in
                        Circle()
                            .fill(i == step ? Theme.accent : Theme.line)
                            .frame(width: 5, height: 5)
                    }
                }
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(Capsule().fill(Theme.surface))
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Schriftgröße: \(Self.sizes[step].name)")
    }

    private var sizePicker: some View {
        HStack(spacing: 6) {
            ForEach(Self.sizes.indices, id: \.self) { i in
                Button {
                    sizeStep = i
                    withAnimation(.easeOut(duration: 0.2)) { showSizes = false }
                } label: {
                    Text("A")
                        .font(.system(size: 12 + CGFloat(i) * 3.5, weight: .bold))
                        .foregroundStyle(i == step ? Theme.onAccent : Theme.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(i == step ? Theme.accent : Theme.surface))
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(Self.sizes[i].name)
                .accessibilityAddTraits(i == step ? .isSelected : [])
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
        .transition(.opacity.combined(with: .move(edge: .top)))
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
    @State private var flashed: Int?

    private static let anchor = UnitPoint(x: 0, y: 0.22)

    static func lineID(_ turn: Int, _ segment: Int) -> Int { turn * 1000 + segment }

    private var currentLine: Int? { position.map { Self.lineID($0.turn, $0.segment) } }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: fontSize * 0.75) {
                    Color.clear.frame(height: 120)
                    ForEach(lyrics.turns) { turn in
                        TurnView(turn: turn, active: position?.turn == turn.id, segment: position?.turn == turn.id ? position?.segment : nil, fontSize: fontSize, flashed: flashed) { s in
                            let id = Self.lineID(turn.id, s.id)
                            holdUntil = Date().addingTimeInterval(0.9)
                            flashed = id
                            seek(s.start)
                            withAnimation(.spring(duration: 0.75, bounce: 0.08)) {
                                proxy.scrollTo(id, anchor: Self.anchor)
                            }
                            Task {
                                try? await Task.sleep(for: .milliseconds(450))
                                if flashed == id {
                                    withAnimation(.easeOut(duration: 0.35)) { flashed = nil }
                                }
                            }
                        }
                    }
                    Color.clear.frame(height: 420)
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
                if let l = currentLine { proxy.scrollTo(l, anchor: Self.anchor) }
            }
            .onChange(of: currentLine) { _, l in
                guard let l, Date() > holdUntil else { return }
                withAnimation(.spring(duration: 0.9, bounce: 0.05)) {
                    proxy.scrollTo(l, anchor: Self.anchor)
                }
            }
            .onChange(of: fontSize) { _, _ in
                if let l = currentLine { proxy.scrollTo(l, anchor: Self.anchor) }
            }
        }
    }
}

struct LineButtonStyle: ButtonStyle {
    let highlighted: Bool

    func makeBody(configuration: Configuration) -> some View {
        let on = configuration.isPressed || highlighted
        configuration.label
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.ink.opacity(on ? 0.09 : 0))
            )
            .padding(.horizontal, -10)
            .padding(.vertical, -6)
            .scaleEffect(configuration.isPressed ? 0.965 : 1, anchor: .leading)
            .animation(.spring(duration: 0.25, bounce: 0.3), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.3), value: highlighted)
    }
}

struct TurnView: View {
    let turn: Turn
    let active: Bool
    let segment: Int?
    let fontSize: Double
    let flashed: Int?
    let tap: (Segment) -> Void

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
            VStack(alignment: .leading, spacing: fontSize * 0.3) {
                ForEach(turn.segments, id: \.line) { s in
                    Button { tap(s) } label: {
                        Text(verbatim: s.text)
                            .font(.system(size: fontSize, weight: .bold))
                            .lineSpacing(fontSize * 0.12)
                            .multilineTextAlignment(.leading)
                            .foregroundStyle(Theme.ink.opacity(active && (segment ?? 0) < s.id ? 0.45 : 1))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(LineButtonStyle(highlighted: flashed == LyricsView.lineID(turn.id, s.id)))
                    .accessibilityHint("Springt zu diesem Satz")
                }
            }
        }
        .opacity(active ? 1 : 0.28)
        .scaleEffect(active ? 1.0 : 0.985, anchor: .leading)
        .animation(.easeInOut(duration: 0.35), value: active)
        .animation(.easeInOut(duration: 0.25), value: segment)
    }
}
