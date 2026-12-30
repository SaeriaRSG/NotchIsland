import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Mode étendu

struct ExpandedContent: View {
    @ObservedObject var model: IslandModel
    @ObservedObject var media: MediaMonitor
    @ObservedObject var privacy: PrivacyMonitor
    @ObservedObject var battery: BatteryMonitor
    @ObservedObject var timer: TimerModel
    @ObservedObject var settings: AppSettings

    var body: some View {
        VStack(spacing: IslandModel.spacing) {
            // Ligne du haut, de part et d'autre de l'encoche
            HStack(spacing: 0) {
                ZStack(alignment: .leading) {
                    Color.clear
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        Text(context.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute().locale(L10n.locale)))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }
                Color.clear.frame(width: model.geometry.notchWidth)
                ZStack(alignment: .trailing) {
                    Color.clear
                    if settings.showBattery && battery.hasBattery {
                        BatteryBadge(level: battery.level, charging: battery.isCharging || battery.onAC)
                    }
                }
            }
            .frame(height: model.geometry.notchHeight)

            if model.showsSearchBar {
                SearchBar(model: model, search: model.search)
                    .frame(height: IslandModel.searchBarHeight)
            }
            if model.searchMode {
                SearchResultsList(search: model.search)
                    .frame(height: model.searchResultsHeight, alignment: .top)
                    .transition(.opacity)
            } else {
                cards.transition(.opacity)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, IslandModel.bottomPadding)
    }

    /// Les cartes du panneau, masquées pendant une recherche.
    @ViewBuilder
    private var cards: some View {
        Group {
            if model.showsAirPodsCard, let info = model.airpodsFlash {
                AirPodsCard(info: info)
                    .frame(height: IslandModel.airpodsCardHeight)
            }
            if model.showsCallCard {
                CallCard(model: model, privacy: privacy)
                    .frame(height: IslandModel.callCardHeight)
            }
            if model.showsMeetingCard {
                MeetingCard(model: model, calendar: model.calendar)
                    .frame(height: IslandModel.meetingCardHeight)
            }
            if model.showsMediaPanel {
                MediaPanel(media: media, onOpen: { model.open(.media) })
                    .frame(height: IslandModel.mediaPanelHeight)
            }
            if model.showsMediaPlaceholder {
                MediaPlaceholder()
                    .frame(height: IslandModel.placeholderHeight)
            }
            if model.showsTimerCard {
                TimerCard(timer: timer)
                    .frame(height: IslandModel.timerCardHeight)
            }
            if model.showsTimerToolbar {
                TimerToolbar(timer: timer)
                    .frame(height: IslandModel.toolbarHeight)
            }
            if model.showsShelfRow {
                ShelfRow(shelf: model.shelf)
                    .frame(height: IslandModel.shelfRowHeight)
            }
            if model.showsDownloadCard {
                DownloadCard(downloads: model.downloads)
                    .frame(height: IslandModel.downloadCardHeight)
            }
            if model.showsReminderCard {
                ReminderCard(calendar: model.calendar)
                    .frame(height: IslandModel.reminderCardHeight)
            }
            if model.showsClipboardRow {
                ClipboardRow(clipboard: model.clipboard)
                    .frame(height: IslandModel.clipboardRowHeight)
            }
            if model.showsNotificationCard, let info = model.recentNotification {
                NotificationCard(info: info, showContent: settings.notificationShowContent,
                                 onOpen: { IslandModel.openApp(bundleID: info.bundleID) },
                                 onDismiss: { model.dismissNotification() })
                    .frame(height: IslandModel.notificationCardHeight)
            }
            if model.showsSystemRow {
                SystemRow(model: model, privacy: privacy, keepAwake: model.keepAwake,
                          micMute: model.micMute, health: model.health)
                    .frame(height: IslandModel.systemRowHeight)
            }
            if model.showsPrivacyRow {
                PrivacyRow(privacy: privacy)
                    .frame(height: IslandModel.privacyRowHeight)
            }
        }
    }
}

struct MediaPanel: View {
    @ObservedObject var media: MediaMonitor
    let onOpen: () -> Void

    private var accent: Color { media.accent.map(Color.init(nsColor:)) ?? .white }

    var body: some View {
        if let track = media.track {
            VStack(spacing: 8) {
                HStack(spacing: 12) {
                    ZStack(alignment: .bottomTrailing) {
                        ArtworkView(image: track.artwork, fallbackIcon: media.appIcon, size: 62, corner: 14)
                        if track.artwork != nil, let icon = media.appIcon {
                            Image(nsImage: icon)
                                .resizable()
                                .frame(width: 20, height: 20)
                                .offset(x: 5, y: 5)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onOpen)
                    .help(L("Ouvrir l'app", "Open the app"))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(track.artist.isEmpty ? track.album : track.artist)
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.55))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    WaveformView(color: accent, isPlaying: media.isPlaying, height: 18)
                }

                ProgressRow(media: media, duration: track.duration, accent: accent)

                HStack(spacing: 44) {
                    controlButton("backward.fill", size: 20) { media.previous() }
                    controlButton(media.isPlaying ? "pause.fill" : "play.fill", size: 28) { media.togglePlayPause() }
                    controlButton("forward.fill", size: 20) { media.next() }
                }
                .frame(height: 34)
            }
        }
    }

    private func controlButton(_ symbol: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
    }
}

struct MediaPlaceholder: View {
    var body: some View {
        HStack(spacing: 10) {
            ArtworkView(image: nil, fallbackIcon: nil, size: 40, corner: 10)
            Text(L("Aucune lecture en cours", "Nothing playing"))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.5))
            Spacer()
        }
    }
}

// MARK: - Volume / luminosité

enum HUDSymbols {
    static func symbol(for event: HUDEvent) -> String {
        switch event.kind {
        case .brightness:
            return event.level < 0.5 ? "sun.min.fill" : "sun.max.fill"
        case .volume:
            if event.muted || event.level <= 0.001 { return "speaker.slash.fill" }
            if event.level < 0.34 { return "speaker.wave.1.fill" }
            if event.level < 0.67 { return "speaker.wave.2.fill" }
            return "speaker.wave.3.fill"
        }
    }
}

struct HUDLevelBar: View {
    let level: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.22))
                Capsule().fill(Color.white)
                    .frame(width: geo.size.width * CGFloat(min(max(level, 0), 1)))
            }
        }
        .animation(.easeOut(duration: 0.12), value: level)
    }
}

