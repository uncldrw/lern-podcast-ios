import SwiftUI

struct FlatSlider: View {
    var value: Double
    var range: ClosedRange<Double>
    var height: CGFloat = 6
    var onChange: (Double, Bool) -> Void
    @State private var dragging = false

    var body: some View {
        GeometryReader { geo in
            let span = range.upperBound - range.lowerBound
            let fraction = span > 0 ? min(1, max(0, (value - range.lowerBound) / span)) : 0
            let knob: CGFloat = dragging ? 18 : 12
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.line).frame(height: height)
                Capsule().fill(Theme.accent).frame(width: max(height, geo.size.width * fraction), height: height)
                Circle()
                    .fill(Theme.accent)
                    .frame(width: knob, height: knob)
                    .offset(x: geo.size.width * fraction - knob / 2)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        dragging = true
                        onChange(clamp(g.location.x, geo.size.width), false)
                    }
                    .onEnded { g in
                        dragging = false
                        onChange(clamp(g.location.x, geo.size.width), true)
                    }
            )
            .animation(.easeOut(duration: 0.15), value: dragging)
        }
        .frame(height: 28)
    }

    private func clamp(_ x: CGFloat, _ width: CGFloat) -> Double {
        let f = width > 0 ? min(1, max(0, x / width)) : 0
        return range.lowerBound + Double(f) * (range.upperBound - range.lowerBound)
    }
}

struct IconButton: View {
    let symbol: String
    var size: CGFloat = 22
    var frame: CGFloat = 44
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: frame, height: frame)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .disabled(disabled)
        .opacity(disabled ? 0.3 : 1)
    }
}

struct PlayButton: View {
    let playing: Bool
    var diameter: CGFloat = 72
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(Theme.accent)
                Image(systemName: playing ? "pause.fill" : "play.fill")
                    .font(.system(size: diameter * 0.38, weight: .bold))
                    .foregroundStyle(Theme.onAccent)
                    .offset(x: playing ? 0 : diameter * 0.04)
            }
            .frame(width: diameter, height: diameter)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(playing ? "Pause" : "Abspielen")
    }
}
