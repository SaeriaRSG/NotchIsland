import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Petits composants

struct ArtworkView: View {
    let image: NSImage?
    var fallbackIcon: NSImage? = nil
    let size: CGFloat
    let corner: CGFloat

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else if let fallbackIcon {
                Color.white.opacity(0.08)
                Image(nsImage: fallbackIcon)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .padding(size * 0.12)
            } else {
                Color.white.opacity(0.12)
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}

/// Barres animées de la Dynamic Island de l'iPhone, teintées par la pochette. Figées en pause.
struct WaveformView: View {
    var color: Color = .white
    var isPlaying: Bool = true
    var height: CGFloat = 14

    private let bars = 5

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isPlaying)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: height * 0.16) {
                ForEach(0..<bars, id: \.self) { i in
                    let value = isPlaying ? level(bar: i, time: t) : 0.22
                    Capsule()
                        .fill(color)
                        .frame(width: max(2, height * 0.18), height: max(3, height * value))
                }
            }
            .frame(height: height)
        }
    }

    /// Somme de sinusoïdes déphasées : mouvement irrégulier proche d'un vrai spectre.
    private func level(bar i: Int, time t: Double) -> Double {
        let d = Double(i)
        let a = sin(t * (5.1 + d * 0.9) + d * 1.3)
        let b = sin(t * (2.3 + d * 0.4) + d * 2.1)
        let v = 0.55 + 0.3 * a + 0.15 * b
        let envelope = [0.65, 0.9, 1.0, 0.85, 0.7][i % 5]
        return min(max(v * envelope, 0.18), 1)
    }
}

struct BatteryBadge: View {
    let level: Int
    let charging: Bool

    var body: some View {
        HStack(spacing: 4) {
            Text("\(level)%")
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
            Image(systemName: charging ? "battery.100percent.bolt" : symbol)
                .font(.system(size: 13))
        }
        .foregroundStyle(level <= 20 && !charging ? Color.red : Color.white.opacity(0.8))
    }

    private var symbol: String {
        switch level {
        case 88...: return "battery.100percent"
        case 63..<88: return "battery.75percent"
        case 38..<63: return "battery.50percent"
        case 13..<38: return "battery.25percent"
        default: return "battery.0percent"
        }
    }
}
