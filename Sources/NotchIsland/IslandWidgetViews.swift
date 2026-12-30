import SwiftUI
import AppKit

// MARK: - Téléchargements

/// Petit anneau qui tourne : la taille totale d'un téléchargement n'est pas connue.
struct DownloadSpinner: View {
    let size: CGFloat

    var body: some View {
        TimelineView(.animation) { context in
            let angle = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.2) / 1.2 * 360
            ZStack {
                Circle().stroke(Color.blue.opacity(0.25), lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: 0.3)
                    .stroke(Color.blue, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(angle))
                Image(systemName: "arrow.down")
                    .font(.system(size: size * 0.42, weight: .bold))
                    .foregroundStyle(.blue)
            }
            .frame(width: size, height: size)
        }
    }
}

struct DownloadCard: View {
    @ObservedObject var downloads: DownloadMonitor

    var body: some View {
        if let item = downloads.active.first {
            HStack(spacing: 12) {
                DownloadSpinner(size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(subtitle(item))
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                Button {
                    if let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first {
                        NSWorkspace.shared.open(folder)
                    }
                } label: {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color.white.opacity(0.12)))
                }
                .buttonStyle(PressableStyle())
                .help(L("Ouvrir le dossier Téléchargements", "Open the Downloads folder"))
            }
        }
    }

    private func subtitle(_ item: DownloadItem) -> String {
        var text = DownloadMonitor.format(bytes: item.bytes)
        if downloads.bytesPerSecond > 1024 {
            text += " · " + DownloadMonitor.format(bytes: Int64(downloads.bytesPerSecond)) + "/s"
        }
        if downloads.active.count > 1 {
            text += L(" · \(downloads.active.count - 1) autre(s)", " · \(downloads.active.count - 1) more")
        }
        return text
    }
}

// MARK: - Rappels

struct ReminderCard: View {
    @ObservedObject var calendar: CalendarMonitor

    var body: some View {
        if let reminder = calendar.dueReminders.first {
            HStack(spacing: 10) {
                Button { calendar.complete(reminder) } label: {
                    Image(systemName: "circle")
                        .font(.system(size: 20, weight: .regular))
                        .foregroundStyle(reminder.color.map(Color.init(nsColor:)) ?? .orange)
                }
                .buttonStyle(PressableStyle())
                .help(L("Marquer comme terminé", "Mark as completed"))
                VStack(alignment: .leading, spacing: 1) {
                    Text(reminder.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(subtitle(reminder))
                        .font(.system(size: 11))
                        .foregroundStyle(reminder.isOverdue ? Color.orange : Color.white.opacity(0.55))
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
            }
            .contentShape(Rectangle())
            .onTapGesture { IslandModel.openApp(bundleID: "com.apple.reminders") }
        }
    }

    private func subtitle(_ reminder: ReminderInfo) -> String {
        var parts: [String] = []
        if let due = reminder.due {
            let style = Date.FormatStyle(date: .omitted, time: .shortened).locale(L10n.locale)
            if !Calendar.current.isDateInToday(due) {
                parts.append(L("En retard", "Overdue"))
            } else {
                parts.append((reminder.isOverdue ? L("En retard · ", "Overdue · ") : "") + due.formatted(style))
            }
        }
        let others = calendar.dueReminders.count - 1
        if others > 0 { parts.append(L("\(others) autre(s) aujourd'hui", "\(others) more today")) }
        return parts.isEmpty ? L("Aujourd'hui", "Today") : parts.joined(separator: " · ")
    }
}

// MARK: - Presse-papiers

struct ClipboardRow: View {
    @ObservedObject var clipboard: ClipboardMonitor
    @State private var copied: String?

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.55))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(clipboard.items, id: \.self) { text in
                        Button {
                            clipboard.copy(text)
                            copied = text
                        } label: {
                            Text(copied == text ? L("Copié", "Copied") : Self.preview(text))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .padding(.horizontal, 9)
                                .frame(height: 22)
                                .frame(maxWidth: 140)
                                .background(Capsule().fill(Color.white.opacity(copied == text ? 0.25 : 0.12)))
                        }
                        .buttonStyle(PressableStyle())
                        .help(String(text.prefix(300)))
                    }
                }
            }
            Button { clipboard.clear() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.4))
            }
            .buttonStyle(PressableStyle())
            .help(L("Effacer l'historique", "Clear history"))
        }
    }

    static func preview(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\n", with: " ")
    }
}

// MARK: - Notifications

struct AppIconView: View {
    let bundleID: String
    let size: CGFloat

    var body: some View {
        if let icon = AppIcons.icon(for: bundleID) {
            Image(nsImage: icon).resizable().interpolation(.high).frame(width: size, height: size)
        } else {
            Image(systemName: "bell.badge.fill")
                .font(.system(size: size * 0.6, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
        }
    }
}

struct NotificationCard: View {
    let info: NotificationInfo
    let showContent: Bool
    let onOpen: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            AppIconView(bundleID: info.bundleID, size: 34)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(info.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        Text(Self.age(info.date, now: context.date))
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                }
                if showContent {
                    Text([info.subtitle, info.body].compactMap { $0 }.joined(separator: " — "))
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(2)
                } else {
                    Text(L("Nouveau message", "New message"))
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
            Button(action: onDismiss) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.4))
            }
            .buttonStyle(PressableStyle())
            .help(L("Masquer", "Dismiss"))
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
    }

    static func age(_ date: Date, now: Date) -> String {
        let minutes = Int(now.timeIntervalSince(date) / 60)
        return minutes < 1 ? L("maintenant", "now") : L("il y a \(minutes) min", "\(minutes) min ago")
    }
}

// MARK: - Ligne système : veille, micro, chaleur, disque

struct SystemRow: View {
    @ObservedObject var model: IslandModel
    @ObservedObject var privacy: PrivacyMonitor
    @ObservedObject var keepAwake: KeepAwakeController
    @ObservedObject var micMute: MicMuteController
    @ObservedObject var health: SystemHealthMonitor

    var body: some View {
        HStack(spacing: 6) {
            keepAwakeMenu
            if privacy.micActive {
                chip(micMute.isMuted ? L("Micro coupé", "Mic muted") : L("Couper le micro", "Mute mic"),
                     icon: micMute.isMuted ? "mic.slash.fill" : "mic.fill",
                     tint: micMute.isMuted ? .red : .orange) { micMute.toggle() }
            }
            Spacer(minLength: 4)
            if health.thermalState != .nominal {
                label(SystemHealthMonitor.thermalLabel(health.thermalState), icon: "thermometer.medium",
                      tint: health.isHot ? .red : .yellow)
            }
            if health.diskFreeFraction < AppSettings.shared.diskThreshold {
                label(DownloadMonitor.format(bytes: health.diskFreeBytes) + L(" libres", " free"),
                      icon: "internaldrive", tint: .orange)
            }
        }
    }

    private var keepAwakeMenu: some View {
        Menu {
            ForEach(KeepAwakeController.durations, id: \.self) { minutes in
                Button(KeepAwakeController.label(minutes: minutes)) { keepAwake.start(minutes: minutes) }
            }
            Divider()
            Toggle(L("Continuer capot fermé", "Keep running with the lid closed"),
                   isOn: Binding(get: { keepAwake.lidClosed }, set: { keepAwake.setLidClosed($0) }))
            if keepAwake.isActive {
                Button(L("Laisser l'écran se mettre en veille", "Allow the display to sleep")) { keepAwake.stop() }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: keepAwake.lidClosed ? "laptopcomputer"
                      : keepAwake.isActive ? "cup.and.saucer.fill" : "cup.and.saucer")
                if keepAwake.isActive {
                    TimelineView(.periodic(from: .now, by: 15)) { context in
                        Text(KeepAwakeController.remaining(until: keepAwake.until, now: context.date))
                    }
                } else {
                    Text(L("Rester éveillé", "Stay awake"))
                }
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.yellow)
            .padding(.horizontal, 9)
            .frame(height: 22)
            .background(Capsule().fill(Color.yellow.opacity(keepAwake.isActive ? 0.28 : 0.14)))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(L("Empêcher la mise en veille de l'écran", "Keep the display from sleeping"))
    }

    private func chip(_ title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                Text(title)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 9)
            .frame(height: 22)
            .background(Capsule().fill(tint.opacity(0.18)))
        }
        .buttonStyle(PressableStyle())
    }

    private func label(_ text: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
            Text(text).lineLimit(1)
        }
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(tint)
    }
}
