import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - AirPods

struct AirPodsCard: View {
    let info: AirPodsInfo

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: info.symbol)
                .font(.system(size: 24, weight: .regular))
                .foregroundStyle(.white)
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(info.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(L("Connecté", "Connected"))
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.55))
            }
            Spacer(minLength: 6)
            HStack(spacing: 12) {
                if let left = info.left { gauge(L("G", "L"), left) }
                if let right = info.right { gauge(L("D", "R"), right) }
                if let single = info.single, info.left == nil, info.right == nil { gauge("", single) }
                if let caseLevel = info.caseLevel { gauge(L("Boîtier", "Case"), caseLevel) }
            }
        }
    }

    private func gauge(_ label: String, _ level: Int) -> some View {
        VStack(spacing: 2) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.18), lineWidth: 3)
                Circle()
                    .trim(from: 0, to: CGFloat(level) / 100)
                    .stroke(level <= 20 ? Color.red : Color.green, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(level)")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .frame(width: 26, height: 26)
            if !label.isEmpty {
                Text(label)
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
    }
}

// MARK: - Réunion

enum MeetingFormat {
    static func countdown(_ meeting: MeetingInfo, now: Date) -> String {
        let delay = meeting.start.timeIntervalSince(now)
        if delay <= 0 { return L("En cours", "Now") }
        let minutes = Int((delay / 60).rounded(.up))
        if minutes < 60 { return "\(minutes) min" }
        return "\(minutes / 60) h " + String(format: "%02d", minutes % 60)
    }

    static func subtitle(_ meeting: MeetingInfo, now: Date) -> String {
        let style = Date.FormatStyle(date: .omitted, time: .shortened).locale(L10n.locale)
        let hours = "\(meeting.start.formatted(style)) – \(meeting.end.formatted(style))"
        let delay = meeting.start.timeIntervalSince(now)
        return hours + (delay > 0 ? L(" · dans ", " · in ") + countdown(meeting, now: now) : L(" · en cours", " · now"))
    }
}

struct MeetingCard: View {
    @ObservedObject var model: IslandModel
    @ObservedObject var calendar: CalendarMonitor

    var body: some View {
        if let meeting = calendar.nextMeeting {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(meeting.color.map(Color.init(nsColor:)) ?? .red)
                    .frame(width: 4, height: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(meeting.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    TimelineView(.periodic(from: .now, by: 15)) { context in
                        Text(MeetingFormat.subtitle(meeting, now: context.date))
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.55))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 6)
                if meeting.joinURL != nil {
                    Button { model.open(.meeting) } label: {
                        Text(L("Rejoindre", "Join"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .frame(height: 28)
                            .background(Capsule().fill(Color.green))
                    }
                    .buttonStyle(PressableStyle())
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { model.open(.meeting) }
        }
    }
}

// MARK: - Étagère de fichiers

struct ShelfRow: View {
    @ObservedObject var shelf: ShelfModel

    var body: some View {
        HStack(spacing: 10) {
            if shelf.items.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "tray.and.arrow.down.fill")
                    Text(L("Dépose tes fichiers ici", "Drop your files here"))
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.75))
                .frame(maxWidth: .infinity)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(shelf.items, id: \.self) { url in
                            ShelfItemView(url: url, shelf: shelf)
                        }
                    }
                    .padding(.vertical, 4)
                }
                VStack(spacing: 6) {
                    iconButton("paperplane.fill", help: L("Envoyer par AirDrop", "Send with AirDrop")) { shelf.airDrop() }
                    iconButton("trash", help: L("Vider l'étagère", "Clear the shelf")) { shelf.clear() }
                }
            }
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(shelf.isTargeted ? Color.orange.opacity(0.14) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(shelf.isTargeted ? Color.orange : Color.white.opacity(0.2),
                              style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        )
    }

    private func iconButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 20)
                .background(Circle().fill(Color.white.opacity(0.14)))
        }
        .buttonStyle(PressableStyle())
        .help(help)
    }
}

struct ShelfItemView: View {
    let url: URL
    @ObservedObject var shelf: ShelfModel
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 2) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .frame(width: 30, height: 30)
            Text(url.lastPathComponent)
                .font(.system(size: 9))
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 52)
        }
        .overlay(alignment: .topTrailing) {
            if hovering {
                Button { shelf.remove(url) } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.white, .gray)
                }
                .buttonStyle(.plain)
                .offset(x: 2, y: -4)
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { NSWorkspace.shared.open(url) }
        .onDrag { NSItemProvider(object: url as NSURL) }
        .help(url.lastPathComponent)
    }
}

// MARK: - Appel

struct CallCard: View {
    @ObservedObject var model: IslandModel
    @ObservedObject var privacy: PrivacyMonitor

    var body: some View {
        HStack(spacing: 10) {
            CallIcon(app: model.callApp, size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            HStack(spacing: 4) {
                if privacy.cameraActive { Circle().fill(Color.green).frame(width: 7, height: 7) }
                if privacy.micActive { Circle().fill(Color.orange).frame(width: 7, height: 7) }
            }
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(TimerModel.format(context.date.timeIntervalSince(privacy.activitySince ?? context.date)))
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.green)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { model.open(.call) }
        .help(L("Ouvrir l'app", "Open the app"))
    }

    private var title: String {
        let isCall = model.callApp?.isCallApp ?? false
        if privacy.cameraActive && privacy.micActive { return L("Appel vidéo", "Video call") }
        if privacy.micActive { return isCall ? L("Appel en cours", "Call in progress") : L("Micro en cours d'utilisation", "Microphone in use") }
        return L("Caméra active", "Camera on")
    }

    private var subtitle: String {
        let names = model.visibleMicApps.map(\.name)
        return names.isEmpty ? (privacy.cameraActive ? L("Caméra", "Camera") : L("Micro", "Microphone")) : names.joined(separator: ", ")
    }
}

struct CallIcon: View {
    let app: MicApp?
    let size: CGFloat

    var body: some View {
        if let icon = AppIcons.icon(for: app?.bundleID) {
            Image(nsImage: icon)
                .resizable()
                .frame(width: size, height: size)
        } else {
            ZStack {
                Circle().fill(Color.green)
                Image(systemName: "phone.fill")
                    .font(.system(size: size * 0.48, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: size, height: size)
        }
    }
}

/// Icônes d'apps mises en cache (évite de les relire à chaque rafraîchissement).
enum AppIcons {
    private static var cache: [String: NSImage] = [:]

    static func icon(for bundleID: String?) -> NSImage? {
        guard let bundleID, !bundleID.isEmpty else { return nil }
        if let cached = cache[bundleID] { return cached }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        cache[bundleID] = icon
        return icon
    }
}

// MARK: - Minuteur et chronomètre

struct TimerRing: View {
    @ObservedObject var timer: TimerModel
    let size: CGFloat

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            ZStack {
                Circle().stroke(Color.orange.opacity(0.25), lineWidth: max(2, size * 0.12))
                if timer.mode == .countdown {
                    Circle()
                        .trim(from: 0, to: 1 - timer.progress(at: context.date))
                        .stroke(Color.orange, style: StrokeStyle(lineWidth: max(2, size * 0.12), lineCap: .round))
                        .rotationEffect(.degrees(-90))
                } else {
                    Image(systemName: "stopwatch.fill")
                        .font(.system(size: size * 0.5, weight: .semibold))
                        .foregroundStyle(.orange)
                }
            }
            .frame(width: size, height: size)
        }
    }
}

struct TimerCard: View {
    @ObservedObject var timer: TimerModel

    var body: some View {
        HStack(spacing: 12) {
            TimerRing(timer: timer, size: 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(timer.mode == .countdown ? L("Minuteur", "Timer") : L("Chronomètre", "Stopwatch"))
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.55))
                TimelineView(.periodic(from: .now, by: 0.25)) { context in
                    Text(timer.display(at: context.date))
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.orange)
                }
            }
            Spacer()
            circleButton(timer.isRunning ? "pause.fill" : "play.fill", tint: .orange) { timer.togglePause() }
            circleButton("xmark", tint: .gray) { timer.stop() }
        }
    }

    private func circleButton(_ symbol: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(Circle().fill(tint.opacity(0.22)))
        }
        .buttonStyle(PressableStyle())
    }
}

struct TimerToolbar: View {
    @ObservedObject var timer: TimerModel

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "timer")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.orange)
            ForEach([1, 5, 10, 25], id: \.self) { minutes in
                chip("\(minutes) min") { timer.startCountdown(minutes: Double(minutes)) }
            }
            Spacer(minLength: 4)
            chip(L("Chrono", "Stopwatch"), icon: "stopwatch") { timer.startStopwatch() }
        }
    }

    private func chip(_ title: String, icon: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.orange)
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(Capsule().fill(Color.orange.opacity(0.18)))
        }
        .buttonStyle(PressableStyle())
    }
}

/// Léger rétrécissement à l'appui, comme les boutons de l'iPhone.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.85 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

struct ProgressRow: View {
    @ObservedObject var media: MediaMonitor
    let duration: Double?
    let accent: Color

    var body: some View {
        if let duration, duration > 0 {
            TimelineView(.periodic(from: .now, by: 0.5)) { context in
                let elapsed = min(max(media.elapsed(at: context.date) ?? 0, 0), duration)
                HStack(spacing: 8) {
                    Text(format(elapsed))
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.2))
                            Capsule().fill(Color.white)
                                .frame(width: geo.size.width * CGFloat(elapsed / duration))
                        }
                    }
                    .frame(height: 6)
                    Text("-" + format(duration - elapsed))
                }
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.5))
            }
            .frame(height: 16)
        } else {
            // Flux en direct (pas de durée) : barre pleine discrète
            Capsule().fill(Color.white.opacity(0.2)).frame(height: 6).padding(.vertical, 5)
        }
    }

    private func format(_ seconds: Double) -> String {
        let s = Int(seconds)
        if s >= 3600 { return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60) }
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

struct PrivacyRow: View {
    @ObservedObject var privacy: PrivacyMonitor

    var body: some View {
        HStack(spacing: 14) {
            indicator(symbol: privacy.cameraActive ? "video.fill" : "video.slash",
                      text: privacy.cameraActive ? L("Caméra active", "Camera on") : L("Caméra", "Camera"),
                      color: privacy.cameraActive ? .green : .white.opacity(0.35))
            indicator(symbol: privacy.micActive ? "mic.fill" : "mic.slash",
                      text: micText,
                      color: privacy.micActive ? .orange : .white.opacity(0.35))
            Spacer()
        }
        .font(.system(size: 11, weight: .medium))
        .frame(height: 18)
    }

    private var micText: String {
        guard privacy.micActive else { return L("Micro", "Microphone") }
        let ignored = AppSettings.shared.ignoredApps
        let names = privacy.micApps.filter { !($0.bundleID.map(ignored.contains) ?? false) }.map(\.name)
        return names.isEmpty ? L("Micro actif", "Microphone on") : L("Micro · ", "Microphone · ") + names.joined(separator: ", ")
    }

    private func indicator(symbol: String, text: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
            Text(text).lineLimit(1)
        }
        .foregroundStyle(color)
    }
}

