import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Mode compact (activité principale)

/// Zone de largeur fixe qui garde sa place même vide (évite que le contenu glisse sous l'encoche).
struct Slot<Content: View>: View {
    let width: CGFloat
    let height: CGFloat
    var alignment: Alignment = .center
    @ViewBuilder var content: Content

    var body: some View {
        ZStack(alignment: alignment) {
            Color.clear
            content
        }
        .frame(width: width, height: height)
    }
}

struct CompactContent: View {
    @ObservedObject var model: IslandModel
    @ObservedObject var media: MediaMonitor
    @ObservedObject var privacy: PrivacyMonitor
    @ObservedObject var battery: BatteryMonitor
    @ObservedObject var timer: TimerModel

    var body: some View {
        let h = model.geometry.notchHeight
        HStack(spacing: 0) {
            Slot(width: model.sideWidth, height: h) { leading(height: h) }
            Color.clear.frame(width: model.geometry.notchWidth, height: h)
            Slot(width: model.sideWidth, height: h) { trailing }
        }
    }

    private var accent: Color { media.accent.map(Color.init(nsColor:)) ?? .white }

    @ViewBuilder
    private func leading(height: CGFloat) -> some View {
        switch model.primaryActivity {
        case .hud?:
            if let event = model.hudFlash {
                Image(systemName: HUDSymbols.symbol(for: event))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
            }
        case .lowBattery?:
            Image(systemName: "battery.25percent")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.red)
        case .airpods?:
            if let info = model.airpodsFlash {
                Image(systemName: info.symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
            }
        case .unlock?:
            Image(systemName: "lock.open.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
        case .focus?:
            Image(systemName: SystemStatusMonitor.focusSymbol(model.status.focusModeID ?? model.status.lastFocusModeID))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(model.status.focusModeID != nil ? Color.indigo : Color.gray)
        case .recording?:
            Circle().fill(Color.red).frame(width: 10, height: 10)
        case .meeting?:
            Image(systemName: "calendar")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(model.calendar.nextMeeting?.color.map(Color.init(nsColor:)) ?? .red)
        case .shelf?:
            Image(systemName: "tray.full.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
        case .charging?:
            Image(systemName: battery.isCharging ? "bolt.fill" : "powerplug.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.green)
        case .timerDone?:
            Image(systemName: "bell.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.orange)
        case .notification?:
            if let info = model.notificationFlash {
                AppIconView(bundleID: info.bundleID, size: height - 10)
            }
        case .thermal?:
            Image(systemName: "thermometer.high")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.red)
        case .diskLow?:
            Image(systemName: "internaldrive.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.orange)
        case .keepAwake?:
            Image(systemName: model.keepAwake.lidClosed ? "laptopcomputer" : "cup.and.saucer.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.yellow)
        case .charged?:
            Image(systemName: "battery.100percent.bolt")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.green)
        case .downloadDone?:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.blue)
        case .download?:
            DownloadSpinner(size: height - 14)
        case .call?:
            CallIcon(app: model.callApp, size: height - 12)
        case .timer?:
            TimerRing(timer: timer, size: height - 13)
        case .media?:
            if let track = media.track {
                ArtworkView(image: track.artwork, fallbackIcon: media.appIcon, size: height - 10, corner: 6)
            }
        case .camera?:
            Image(systemName: "video.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.green)
        case nil:
            EmptyView()
        }
    }

    @ViewBuilder
    private var trailing: some View {
        switch model.primaryActivity {
        case .hud?:
            if let event = model.hudFlash {
                HUDLevelBar(level: event.muted ? 0 : event.level)
                    .frame(width: model.sideWidth - 18, height: 5)
            }
        case .lowBattery?:
            Text("\(battery.level)%")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.red)
        case .airpods?:
            if let level = model.airpodsFlash?.lowest {
                Text("\(level)%")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(level <= 20 ? Color.red : Color.green)
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.green)
            }
        case .unlock?:
            EmptyView()
        case .focus?:
            Text(model.status.focusModeID != nil ? L("Activé", "On") : L("Désactivé", "Off"))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(model.status.focusModeID != nil ? Color.indigo : Color.gray)
        case .recording?:
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(TimerModel.format(context.date.timeIntervalSince(model.status.recordingSince ?? context.date)))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.red)
            }
        case .meeting?:
            if let meeting = model.calendar.nextMeeting {
                TimelineView(.periodic(from: .now, by: 15)) { context in
                    Text(MeetingFormat.countdown(meeting, now: context.date))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
            }
        case .shelf?:
            Text("\(model.shelf.items.count)")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
        case .charging?:
            Text("\(battery.level)%")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.green)
        case .timerDone?:
            Text("0:00")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.orange)
        case .notification?:
            if let info = model.notificationFlash {
                Text(info.title)
                    .font(.system(size: 10, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundStyle(.white)
            }
        case .thermal?:
            Text(SystemHealthMonitor.thermalLabel(model.health.thermalState))
                .font(.system(size: 10, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(.red)
        case .diskLow?:
            Text("\(Int((model.health.diskFreeFraction * 100).rounded()))%")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.orange)
        case .keepAwake?:
            TimelineView(.periodic(from: .now, by: 15)) { context in
                Text(KeepAwakeController.remaining(until: model.keepAwake.until, now: context.date))
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(.yellow)
            }
        case .charged?:
            Text("100%")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.green)
        case .downloadDone?:
            Text(L("Terminé", "Done"))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.blue)
        case .download?:
            Text(DownloadMonitor.format(bytes: model.downloads.active.first?.bytes ?? 0))
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(.blue)
        case .call?:
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(TimerModel.format(context.date.timeIntervalSince(privacy.activitySince ?? context.date)))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.green)
            }
        case .timer?:
            TimelineView(.periodic(from: .now, by: 0.25)) { context in
                Text(timer.display(at: context.date))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.orange)
            }
        case .media?:
            WaveformView(color: accent, isPlaying: media.isPlaying, height: 14)
        case .camera?:
            Circle().fill(Color.green).frame(width: 7, height: 7)
        case nil:
            EmptyView()
        }
    }
}

// MARK: - Points caméra / micro (discrets, comme macOS)

struct PrivacyDots: View {
    @ObservedObject var model: IslandModel
    @ObservedObject var privacy: PrivacyMonitor

    var body: some View {
        VStack(spacing: 3) {
            if model.showsCamera { Circle().fill(Color.green).frame(width: 6, height: 6) }
            if model.showsCall { Circle().fill(model.micMute.isMuted ? Color.red : Color.orange).frame(width: 6, height: 6) }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Bulle (activité secondaire)

struct BubbleView: View {
    let activity: IslandActivity
    @ObservedObject var model: IslandModel
    @ObservedObject var media: MediaMonitor
    @ObservedObject var privacy: PrivacyMonitor
    @ObservedObject var timer: TimerModel

    var body: some View {
        let d = model.bubbleDiameter
        ZStack {
            Circle().fill(Color.black)
            switch activity {
            case .hud:
                if let event = model.hudFlash {
                    Image(systemName: HUDSymbols.symbol(for: event))
                        .font(.system(size: d * 0.36, weight: .semibold))
                        .foregroundStyle(.white)
                }
            case .lowBattery:
                Image(systemName: "battery.25percent")
                    .font(.system(size: d * 0.36, weight: .semibold))
                    .foregroundStyle(.red)
            case .airpods:
                Image(systemName: model.airpodsFlash?.symbol ?? "airpods")
                    .font(.system(size: d * 0.4, weight: .semibold))
                    .foregroundStyle(.white)
            case .unlock:
                Image(systemName: "lock.open.fill")
                    .font(.system(size: d * 0.36, weight: .semibold))
                    .foregroundStyle(.white)
            case .focus:
                Image(systemName: SystemStatusMonitor.focusSymbol(model.status.focusModeID ?? model.status.lastFocusModeID))
                    .font(.system(size: d * 0.36, weight: .semibold))
                    .foregroundStyle(Color.indigo)
            case .recording:
                Circle().fill(Color.red).frame(width: d * 0.32, height: d * 0.32)
            case .meeting:
                Image(systemName: "calendar")
                    .font(.system(size: d * 0.38, weight: .semibold))
                    .foregroundStyle(model.calendar.nextMeeting?.color.map(Color.init(nsColor:)) ?? .red)
            case .shelf:
                Image(systemName: "tray.full.fill")
                    .font(.system(size: d * 0.36, weight: .semibold))
                    .foregroundStyle(.white)
            case .media:
                ArtworkView(image: media.track?.artwork, fallbackIcon: media.appIcon, size: d - 8, corner: (d - 8) / 2)
            case .timer:
                TimerRing(timer: timer, size: d - 11)
            case .call:
                CallIcon(app: model.callApp, size: d - 12)
            case .camera:
                Image(systemName: "video.fill")
                    .font(.system(size: d * 0.36, weight: .semibold))
                    .foregroundStyle(.green)
            case .charging:
                Image(systemName: "bolt.fill")
                    .font(.system(size: d * 0.4, weight: .semibold))
                    .foregroundStyle(.green)
            case .timerDone:
                Image(systemName: "bell.fill")
                    .font(.system(size: d * 0.4, weight: .semibold))
                    .foregroundStyle(.orange)
            case .notification:
                if let info = model.notificationFlash {
                    AppIconView(bundleID: info.bundleID, size: d - 8)
                }
            case .thermal:
                Image(systemName: "thermometer.high")
                    .font(.system(size: d * 0.38, weight: .semibold))
                    .foregroundStyle(.red)
            case .diskLow:
                Image(systemName: "internaldrive.fill")
                    .font(.system(size: d * 0.36, weight: .semibold))
                    .foregroundStyle(.orange)
            case .keepAwake:
                Image(systemName: model.keepAwake.lidClosed ? "laptopcomputer" : "cup.and.saucer.fill")
                    .font(.system(size: d * 0.36, weight: .semibold))
                    .foregroundStyle(.yellow)
            case .charged:
                Image(systemName: "battery.100percent.bolt")
                    .font(.system(size: d * 0.34, weight: .semibold))
                    .foregroundStyle(.green)
            case .downloadDone:
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: d * 0.4, weight: .semibold))
                    .foregroundStyle(.blue)
            case .download:
                DownloadSpinner(size: d - 12)
            }
        }
    }
}

// MARK: - Repos : infos de part et d'autre de l'encoche

struct IdleContent: View {
    @ObservedObject var model: IslandModel
    @ObservedObject var battery: BatteryMonitor
    @ObservedObject var settings: AppSettings

    var body: some View {
        let h = model.geometry.notchHeight
        HStack(spacing: 0) {
            Slot(width: model.sideWidth, height: h) {
                IdleItemView(item: settings.idleLeft, model: model, battery: battery, metrics: model.metrics)
            }
            Color.clear.frame(width: model.geometry.notchWidth, height: h)
            Slot(width: model.sideWidth, height: h) {
                IdleItemView(item: settings.idleRight, model: model, battery: battery, metrics: model.metrics)
            }
        }
    }
}

struct IdleItemView: View {
    let item: IdleInfo
    @ObservedObject var model: IslandModel
    @ObservedObject var battery: BatteryMonitor
    @ObservedObject var metrics: SystemMetricsMonitor

    var body: some View {
        switch item {
        case .none:
            EmptyView()
        case .clock:
            TimelineView(.periodic(from: .now, by: 1)) { context in
                label(context.date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(L10n.locale)))
            }
        case .date:
            TimelineView(.periodic(from: .now, by: 60)) { context in
                label(context.date.formatted(.dateTime.weekday(.abbreviated).day().locale(L10n.locale)))
            }
        case .battery:
            if battery.hasBattery {
                HStack(spacing: 3) {
                    if battery.isCharging || battery.onAC {
                        Image(systemName: "bolt.fill").font(.system(size: 9, weight: .bold))
                    }
                    label("\(battery.level)%", color: batteryColor)
                }
                .foregroundStyle(batteryColor)
            }
        case .airpods:
            if let info = model.airpods.connected {
                HStack(spacing: 3) {
                    Image(systemName: info.symbol).font(.system(size: 10, weight: .semibold))
                    if let level = info.lowest {
                        label("\(level)%", color: level <= 20 ? .red : .white)
                    }
                }
                .foregroundStyle(info.lowest.map { $0 <= 20 } == true ? Color.red : Color.white)
            }
        case .meeting:
            if let meeting = model.calendar.nextMeeting {
                TimelineView(.periodic(from: .now, by: 15)) { context in
                    let soon = meeting.start.timeIntervalSince(context.date) <= 3600
                    label(soon ? MeetingFormat.countdown(meeting, now: context.date)
                               : meeting.start.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(L10n.locale)),
                          color: meeting.color.map(Color.init(nsColor:)) ?? .white)
                }
            }
        case .cpu:
            metric("cpu", metrics.cpu)
        case .memory:
            metric("memorychip", metrics.memory)
        case .weather:
            if let weather = model.weather.current {
                HStack(spacing: 3) {
                    Image(systemName: WeatherMonitor.symbol(code: weather.code, isDay: weather.isDay))
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: 10, weight: .semibold))
                    label("\(Int(weather.temperature.rounded()))°")
                }
            }
        case .disk:
            metric("internaldrive", 1 - model.health.diskFreeFraction)
        case .reminders:
            let reminders = model.calendar.dueReminders
            if !reminders.isEmpty {
                HStack(spacing: 3) {
                    Image(systemName: "checklist").font(.system(size: 10, weight: .semibold))
                    label("\(reminders.count)", color: reminders.contains(where: \.isOverdue) ? .orange : .white)
                }
                .foregroundStyle(reminders.contains(where: \.isOverdue) ? Color.orange : Color.white)
            }
        }
    }

    private var batteryColor: Color {
        if battery.isCharging || battery.onAC { return .green }
        return battery.level <= 20 ? .red : .white
    }

    private func label(_ text: String, color: Color = .white) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(color)
    }

    private func metric(_ symbol: String, _ value: Double) -> some View {
        HStack(spacing: 3) {
            Image(systemName: symbol).font(.system(size: 9, weight: .semibold))
            Text("\(Int((value * 100).rounded()))%")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .monospacedDigit()
        }
        .foregroundStyle(value >= 0.85 ? Color.orange : Color.white)
    }
}

