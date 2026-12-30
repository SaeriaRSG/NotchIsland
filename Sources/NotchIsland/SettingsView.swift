import SwiftUI
import AppKit
import ServiceManagement
import UniformTypeIdentifiers

/// Section « Soutenir Notch Island » : un mot et un bouton de don.
/// Le lien vient de la clé `NIDonationURL` de Info.plist ; sans lien, la section n'apparaît pas.
struct DonationSection: View {
    let url: URL?

    static var configuredURL: URL? {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "NIDonationURL") as? String,
              let url = URL(string: text.trimmingCharacters(in: .whitespaces)),
              url.scheme == "https" else { return nil }
        return url
    }

    var body: some View {
        if let url {
            Section(L("Soutenir Notch Island", "Support Notch Island")) {
                HStack(alignment: .center, spacing: 14) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(.pink)
                    Text(L("Notch Island est gratuit et le restera toujours. Si tu veux me soutenir avec un petit don ou un café, je t'en serai très reconnaissant.", "Notch Island is free and will stay free forever. If you'd like to support me with a tip or a coffee, I'd be very grateful."))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button {
                        NSWorkspace.shared.open(url)
                    } label: {
                        Label(L("Faire un don", "Donate"), systemImage: "cup.and.saucer.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .help(url.host ?? "")
                }
            }
        }
    }
}

/// Onglets de la fenêtre de réglages, un par sujet.
enum SettingsTab: Hashable, CaseIterable {
    case notch, background, theme, widgets, general
}

struct SettingsView: View {
    @ObservedObject var settings = AppSettings.shared
    @ObservedObject var hud: SystemHUDMonitor
    @ObservedObject var calendar: CalendarMonitor
    @ObservedObject var status: SystemStatusMonitor
    @ObservedObject private var updates = UpdateChecker.shared
    @ObservedObject private var weather = WeatherMonitor.shared
    @ObservedObject private var notifications = NotificationMonitor.shared
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    @State private var tab: SettingsTab

    init(hud: SystemHUDMonitor, calendar: CalendarMonitor, status: SystemStatusMonitor, tab: SettingsTab = .notch) {
        self.hud = hud
        self.calendar = calendar
        self.status = status
        _tab = State(initialValue: tab)
    }

    var body: some View {
        // Un onglet par sujet : l'île dans l'encoche, le fond de la barre de menus, le thème, ce que l'île
        // affiche, et l'app elle-même.
        TabView(selection: $tab) {
            notchTab
                .tabItem { Label(L("Encoche", "Notch"), systemImage: "capsule") }
                .tag(SettingsTab.notch)
            backgroundTab
                .tabItem { Label(L("Fond", "Background"), systemImage: "menubar.rectangle") }
                .tag(SettingsTab.background)
            themeTab
                .tabItem { Label(L("Thème", "Theme"), systemImage: "paintpalette") }
                .tag(SettingsTab.theme)
            widgetsTab
                .tabItem { Label(L("Widgets", "Widgets"), systemImage: "square.grid.2x2") }
                .tag(SettingsTab.widgets)
            generalTab
                .tabItem { Label(L("Général", "General"), systemImage: "gearshape") }
                .tag(SettingsTab.general)
        }
        .padding(.top, 6)
        .frame(width: 560, height: 740)
    }

    // MARK: - Encoche : l'île et son comportement

    private var notchTab: some View {
        Form {
            Section(L("Île", "Island")) {
                Toggle(L("Activer l'île", "Enable the island"), isOn: $settings.islandEnabled)
                Text(L("L'île recouvre l'encoche et s'agrandit pour afficher les activités en cours.", "The island covers the notch and grows to show running activities."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section(L("Au repos", "When idle")) {
                Picker(L("À gauche de l'encoche", "Left of the notch"), selection: $settings.idleLeft) {
                    ForEach(IdleInfo.allCases) { info in Text(info.label).tag(info) }
                }
                Picker(L("À droite de l'encoche", "Right of the notch"), selection: $settings.idleRight) {
                    ForEach(IdleInfo.allCases) { info in Text(info.label).tag(info) }
                }
                Text(L("Affichées quand aucune activité n'est en cours (avec « Rien » des deux côtés, l'île reste invisible).", "Shown when no activity is running (with “Nothing” on both sides, the island stays invisible)."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .disabled(!settings.islandEnabled)

            Section(L("Ouverture", "Opening")) {
                Toggle(L("Agrandir au survol", "Expand on hover"), isOn: $settings.expandOnHover)
                LabeledSlider(title: L("Délai de survol", "Hover delay"), value: $settings.hoverDelay, range: 0...1) {
                    String(format: "%.2f s", $0)
                }
                .disabled(!settings.expandOnHover)
                LabeledSlider(title: L("Largeur étendue", "Expanded width"), value: $settings.expandedWidth, range: 340...560) { "\(Int($0)) pt" }
                LabeledSlider(title: L("Marge sous l'encoche", "Margin below the notch"), value: $settings.notchCoverMargin, range: 0...3) {
                    String(format: "%.1f pt", $0)
                }
                .help(L("À augmenter si l'encoche dépasse d'un pixel sous l'île (MacBook Air).",
                        "Raise it if the notch sticks out a pixel below the island (MacBook Air)."))
                Toggle(L("Retour haptique (trackpad)", "Haptic feedback (trackpad)"), isOn: $settings.haptics)
            }
            .disabled(!settings.islandEnabled)

            Section(L("Raccourci clavier", "Keyboard shortcut")) {
                Picker(L("Raccourci", "Shortcut"), selection: $settings.hotKey) {
                    ForEach(HotKeyChoice.allCases) { choice in Text(choice.label).tag(choice) }
                }
                Text(settings.hotKeyFailed
                     ? L("Ce raccourci est déjà utilisé par une autre app : choisis-en un autre.", "This shortcut is already used by another app: pick another one.")
                     : L("Ouvre ou referme l'île depuis n'importe quelle app.", "Opens or closes the island from any app."))
                    .font(.callout)
                    .foregroundStyle(settings.hotKeyFailed ? Color.orange : Color.secondary)
            }
            .disabled(!settings.islandEnabled)
        }
        .formStyle(.grouped)
    }

    // MARK: - Fond : ce qui est dessiné dans la barre de menus autour de l'encoche

    private var backgroundTab: some View {
        Form {
            Section(L("Fond de la barre de menus", "Menu bar background")) {
                Picker(L("Style", "Style"), selection: $settings.notchStyle) {
                    ForEach(NotchStyle.allCases) { style in
                        Text(style.label).tag(style)
                    }
                }
                Text(settings.notchStyle.detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if settings.notchStyle.usesBackdrop {
                    Toggle(L("Afficher le fond", "Show background"), isOn: $settings.gradientEnabled)
                }
            }

            if settings.notchStyle.usesBackdrop {
                Section(L("Réglages du style", "Style settings")) {
                    switch settings.notchStyle {
                    case .gradient, .verticalGradient:
                        if settings.notchStyle == .gradient {
                            GradientPreview(settings: settings)
                        }
                        LabeledSlider(title: L("Jusqu'où", "Reach"), value: $settings.gradientReach, range: 0...1) { "\(Int(($0 * 100).rounded())) %" }
                        LabeledSlider(title: L("Zone pleine", "Solid area"), value: $settings.gradientSolid, range: 0...1) { "\(Int(($0 * 100).rounded())) %" }
                        LabeledSlider(title: L("Échelle du fondu", "Fade scale"), value: $settings.gradientCurve, range: 0.25...4) { curveLabel($0) }
                        LabeledSlider(title: L("Opacité", "Opacity"), value: $settings.gradientIntensity, range: 0...1) { "\(Int(($0 * 100).rounded())) %" }
                        Toggle(settings.notchStyle == .gradient
                               ? L("Inverser : noir vers les bords, transparent près de l'encoche", "Reverse: black towards the edges, clear near the notch")
                               : L("Inverser : transparent en haut, noir vers le bas", "Reverse: clear at the top, black towards the bottom"),
                               isOn: $settings.gradientReversed)
                        if settings.gradientReversed && !settings.islandEnabled {
                            Text(L("L'île est désactivée : avec le sens inversé, l'encoche redevient visible.", "The island is off: with the reversed direction, the notch shows again."))
                                .font(.callout)
                                .foregroundStyle(.orange)
                        }
                    case .bezel:
                        LabeledSlider(title: L("Arrondi des coins", "Corner radius"), value: $settings.bezelRadius, range: 0...30) { "\(Int($0)) pt" }
                    case .glass:
                        LabeledSlider(title: L("Teinte sombre", "Dark tint"), value: $settings.glassTint, range: 0...1) { "\(Int(($0 * 100).rounded())) %" }
                        Picker(L("Dégradé", "Gradient"), selection: $settings.glassFade) {
                            ForEach(GlassFade.allCases) { fade in
                                Text(fade.label).tag(fade)
                            }
                        }
                    case .melted:
                        EmptyView()
                    }
                }
                .disabled(!settings.gradientEnabled)

                Section(L("Position", "Position")) {
                    Picker(L("Position du fond", "Background position"), selection: $settings.gradientPlacement) {
                        ForEach(GradientPlacement.allCases) { placement in
                            Text(placement.label).tag(placement)
                        }
                    }
                    Text(L("Le thème choisi dans l'onglet Thème peut aussi habiller ce fond.", "The theme picked in the Theme tab can also dress this background."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .disabled(!settings.gradientEnabled)
            }

            if settings.notchStyle.usesMeltedEars {
                Section(L("Arrondis de l'encoche", "Notch curves")) {
                    LabeledSlider(title: L("Taille des arrondis", "Curve size"), value: $settings.earSize, range: 0...30) { "\(Int($0)) pt" }
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Thème : matière, couleur et fondus de l'île

    private var themeTab: some View {
        Form {
            Section(L("Thème", "Theme")) {
                ThemeSettingsSection(settings: settings)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Widgets : ce que l'île affiche

    private var widgetsTab: some View {
        Form {
            Section {
                Text(L("Une activité en cours (lecture, appel, minuteur, chargeur branché) s'affiche toujours dans l'île. Ces réglages choisissent ce qui s'y ajoute, et ce qui reste visible au repos.", "A running activity (playback, call, timer, charger plugged in) always shows in the island. These settings choose what else appears, and what stays visible when idle."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if !settings.islandEnabled {
                    Text(L("L'île est désactivée (onglet Encoche) : ces réglages n'ont pas d'effet pour l'instant.", "The island is off (Notch tab): these settings have no effect for now."))
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
            }

            Section(L("Lecture multimédia", "Media playback")) {
                Toggle(L("Lecteur multimédia (« Aucune lecture en cours »)", "Media player (“Nothing playing”)"), isOn: $settings.showMedia)
                Toggle(L("Masquer la lecture quand la vidéo est déjà à l'écran", "Hide playback when the video is already on screen"), isOn: $settings.hideVisibleVideo)
                Text(L("Sur la page de la vidéo ou en plein écran, la pilule disparaît ; elle revient dès que tu changes d'onglet ou d'app. Les commandes restent dans l'île ouverte.", "On the video's page or in full screen, the pill goes away; it comes back as soon as you switch tab or app. The controls stay in the open island."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .disabled(!settings.islandEnabled)

            Section(L("Volume et luminosité", "Volume and brightness")) {
                Toggle(L("Volume et luminosité dans l'île", "Volume and brightness in the island"), isOn: $settings.showSystemHUD)
                Toggle(L("Remplacer la bulle de volume / luminosité de macOS", "Replace the macOS volume / brightness HUD"), isOn: $settings.replaceSystemHUD)
                    .disabled(!settings.showSystemHUD)
                if settings.replaceSystemHUD {
                    if hud.tapActive {
                        Text(L("Actif : les touches volume et luminosité sont gérées par Notch Island.", "Active: volume and brightness keys are handled by Notch Island."))
                            .font(.callout)
                            .foregroundStyle(.green)
                    } else {
                        // macOS peut afficher Notch Island comme déjà activée alors que l'autorisation vise une
                        // ancienne version de l'app (signature différente) : il faut alors la retirer puis la rajouter.
                        HStack(alignment: .top) {
                            Text(L("Inactif : l'autorisation d'Accessibilité manque. Réglages Système → Confidentialité et sécurité → Accessibilité → activer Notch Island. Si elle y est déjà activée, l'autorisation date d'une ancienne version : sélectionnez-la, retirez-la avec « – », puis rajoutez-la.", "Inactive: the Accessibility permission is missing. System Settings → Privacy & Security → Accessibility → enable Notch Island. If it is already enabled there, the permission belongs to an older version: select it, remove it with “–”, then add it again."))
                                .font(.callout)
                                .foregroundStyle(.orange)
                            Spacer(minLength: 12)
                            Button(L("Ouvrir", "Open")) {
                                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                                    NSWorkspace.shared.open(url)
                                }
                            }
                        }
                    }
                }
            }
            .disabled(!settings.islandEnabled)

            Section(L("Calendrier et rappels", "Calendar and reminders")) {
                Toggle(L("Réunions du Calendrier", "Calendar meetings"), isOn: $settings.showCalendar)
                    .onChange(of: settings.showCalendar) { _ in calendar.requestAccessIfNeeded() }
                if settings.showCalendar && !calendar.authorized {
                    Text(L("Accès au Calendrier refusé ou en attente : Réglages Système → Confidentialité et sécurité → Calendriers.", "Calendar access denied or pending: System Settings → Privacy & Security → Calendars."))
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
                Toggle(L("Rappels du jour", "Today's reminders"), isOn: $settings.showReminders)
                if settings.showReminders && !calendar.remindersAuthorized {
                    Text(L("Accès aux Rappels refusé ou en attente : Réglages Système → Confidentialité et sécurité → Rappels.", "Reminders access denied or pending: System Settings → Privacy & Security → Reminders."))
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
            }
            .disabled(!settings.islandEnabled)

            Section(L("Outils", "Tools")) {
                Toggle(L("Barre de recherche (apps et fichiers)", "Search bar (apps and files)"), isOn: $settings.showSearch)
                if settings.showSearch {
                    Text(L("En haut de l'île ouverte. Le raccourci clavier de l'île y place le curseur : tapez, ↑ ↓ pour choisir, Retour pour ouvrir, Échap pour fermer.", "At the top of the open island. The island's keyboard shortcut puts the cursor in it: type, ↑ ↓ to choose, Return to open, Esc to close."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Toggle(L("Boutons du minuteur et du chronomètre", "Timer and stopwatch buttons"), isOn: $settings.showTimer)
                Toggle(L("Étagère de fichiers (glisser des fichiers sur l'encoche)", "File shelf (drag files onto the notch)"), isOn: $settings.showShelf)
                Toggle(L("Téléchargements en cours (Safari, Chrome, Firefox…)", "Downloads in progress (Safari, Chrome, Firefox…)"), isOn: $settings.showDownloads)
                Toggle(L("Historique du presse-papiers (5 derniers textes)", "Clipboard history (last 5 texts)"), isOn: $settings.showClipboard)
                if settings.showClipboard {
                    Text(L("Gardé en mémoire seulement, effacé à la fermeture. Les mots de passe copiés depuis un gestionnaire sont ignorés.", "Kept in memory only, cleared on quit. Passwords copied from a password manager are skipped."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text(L("Ville pour la météo", "Weather city"))
                    TextField(L("ex. Lyon", "e.g. London"), text: $settings.weatherCity)
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.trailing)
                }
                if let error = weather.error {
                    Text(error).font(.callout).foregroundStyle(.orange)
                } else if let current = weather.current {
                    Text(L("\(current.place) : \(Int(current.temperature.rounded()))°. Choisis « Météo » à gauche ou à droite de l'encoche (onglet Encoche).", "\(current.place): \(Int(current.temperature.rounded()))°. Pick “Weather” left or right of the notch (Notch tab)."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    Text(L("Données Open-Meteo : seule la ville saisie est envoyée.", "Open-Meteo data: only the city you type is sent."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .disabled(!settings.islandEnabled)

            Section(L("État du Mac", "Mac status")) {
                Toggle(L("Niveau de batterie", "Battery level"), isOn: $settings.showBattery)
                Toggle(L("Alerte « Batterie chargée » à 100 %", "“Fully charged” alert at 100%"), isOn: $settings.showFullCharge)
                Toggle(L("État caméra et micro", "Camera and microphone status"), isOn: $settings.showPrivacy)
                Toggle(L("Mode Concentration", "Focus mode"), isOn: $settings.showFocus)
                if settings.showFocus && !status.focusReadable {
                    Text(L("Pour détecter Concentration, ajoute Notch Island dans Réglages Système → Confidentialité et sécurité → Accès complet au disque.", "To detect Focus, add Notch Island in System Settings → Privacy & Security → Full Disk Access."))
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
                Toggle(L("Alerte quand le Mac chauffe", "Alert when the Mac gets hot"), isOn: $settings.showThermal)
                Toggle(L("Alerte d'espace disque faible", "Low disk space alert"), isOn: $settings.showDiskAlert)
                LabeledSlider(title: L("Seuil", "Threshold"), value: $settings.diskThreshold, range: 0.02...0.3) { "\(Int(($0 * 100).rounded())) %" }
                    .disabled(!settings.showDiskAlert)
                Text(L("Les connexions d'AirPods, le déverrouillage, l'enregistrement d'écran et les alertes de batterie faible (20 % et 10 %) s'affichent toujours. Dans l'île ouverte : bouton « Rester éveillé » (l'écran ne se met plus en veille ; son option « Continuer capot fermé » laisse le Mac tourner écran rabattu) et, pendant un appel, « Couper le micro » pour toutes les apps ; le micro est réactivé à la fin de l'appel.", "AirPods connections, unlocking, screen recording and low battery alerts (20% and 10%) are always shown. In the open island: a “Stay awake” button (the display no longer sleeps; its “Keep running with the lid closed” option keeps the Mac working with the lid shut) and, during a call, “Mute mic” for every app; the mic is turned back on when the call ends."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .disabled(!settings.islandEnabled)

            Section(L("Notifications", "Notifications")) {
                Toggle(L("Afficher les notifications dans l'île", "Show notifications in the island"), isOn: $settings.showNotifications)
                if settings.showNotifications {
                    if !notifications.readable {
                        Text(L("Pour lire les notifications, ajoute Notch Island dans Réglages Système → Confidentialité et sécurité → Accès complet au disque, puis relance l'app.", "To read notifications, add Notch Island in System Settings → Privacy & Security → Full Disk Access, then relaunch the app."))
                            .font(.callout)
                            .foregroundStyle(.orange)
                    }
                    Toggle(L("Toutes les apps", "All apps"), isOn: $settings.notificationAllApps)
                    if !settings.notificationAllApps {
                        ForEach(NotificationMonitor.knownApps, id: \.id) { app in
                            Toggle(isOn: Binding(
                                get: { settings.notificationApps.contains(app.id) },
                                set: { on in
                                    settings.notificationApps.removeAll { $0 == app.id }
                                    if on { settings.notificationApps.append(app.id) }
                                })) {
                                HStack(spacing: 8) {
                                    if let icon = AppIcons.icon(for: app.id) {
                                        Image(nsImage: icon).resizable().frame(width: 18, height: 18)
                                    }
                                    Text(app.name)
                                }
                            }
                        }
                    }
                    Toggle(L("Afficher le texte des messages", "Show message text"), isOn: $settings.notificationShowContent)
                    Toggle(L("Ouvrir l'île quelques secondes à chaque notification", "Open the island for a few seconds on each notification"), isOn: $settings.notificationExpand)
                    Text(L("macOS n'offre pas d'accès officiel aux notifications : Notch Island lit la base du Centre de notifications. Une mise à jour de macOS peut la changer. La bannière de macOS reste affichée ; tu peux la désactiver app par app dans Réglages Système → Notifications.", "macOS has no official access to notifications: Notch Island reads the Notification Center database. A macOS update may change it. The macOS banner still shows; you can turn it off per app in System Settings → Notifications."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .disabled(!settings.islandEnabled)

            Section(L("Apps ignorées", "Ignored apps")) {
                Text(L("Leur lecture et leurs appels n'apparaissent jamais dans l'île. Ignorer un navigateur masque aussi YouTube dans ce navigateur.", "Their playback and calls never appear in the island. Ignoring a browser also hides YouTube in that browser."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                ForEach(settings.ignoredApps, id: \.self) { bundleID in
                    HStack(spacing: 8) {
                        if let icon = AppIcons.icon(for: bundleID) {
                            Image(nsImage: icon).resizable().frame(width: 18, height: 18)
                        }
                        Text(Self.appName(bundleID))
                        Spacer()
                        Button {
                            settings.ignoredApps.removeAll { $0 == bundleID }
                        } label: {
                            Image(systemName: "minus.circle.fill").foregroundStyle(.red)
                        }
                        .buttonStyle(.borderless)
                        .help(L("Ne plus ignorer", "Stop ignoring"))
                    }
                }
                Button(L("Ajouter une app…", "Add an app…")) { addIgnoredApps() }
            }
        }
        .formStyle(.grouped)
    }

    private var generalTab: some View {
        Form {
            Section(L("Général", "General")) {
                Picker(L("Langue", "Language"), selection: $settings.language) {
                    ForEach(AppLanguage.allCases) { language in Text(language.label).tag(language) }
                }
                Toggle(L("Afficher sur tous les écrans", "Show on all screens"), isOn: $settings.allScreens)
                Toggle(L("Cacher l'île sur les écrans sans encoche", "Hide the island on screens without a notch"),
                       isOn: $settings.hideWithoutNotch)
                Text(L("Sur un téléviseur ou un moniteur, l'île reste hors de vue (jeu ou film en plein écran) et sort quand la souris vient se plaquer contre le haut de l'écran, au centre.", "On a TV or an external monitor, the island stays out of sight (full-screen game or film) and comes out when the pointer is pushed against the top of the screen, in the centre."))
                    .font(.caption).foregroundStyle(.secondary)
                Toggle(L("Lancer à l'ouverture de session", "Launch at login"), isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { enabled in updateLoginItem(enabled) }
                if let loginError {
                    Text(loginError).font(.caption).foregroundStyle(.red)
                }
            }

            DonationSection(url: DonationSection.configuredURL)

            Section(L("À propos", "About")) {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Notch Island").font(.title3.weight(.semibold))
                        Text(L("Version", "Version") + " \(UpdateChecker.currentVersion) (\(UpdateChecker.build))")
                            .foregroundStyle(.secondary)
                        Text(L("Transforme l'encoche du Mac en Dynamic Island.", "Turns the Mac notch into a Dynamic Island."))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                if updates.isConfigured {
                    HStack {
                        updateStatusText
                        Spacer()
                        if case .available = updates.status {
                            if updates.canInstall {
                                Button(L("Installer et relancer", "Install and relaunch")) { updates.install() }
                                    .buttonStyle(.borderedProminent)
                            } else {
                                Button(L("Voir la version", "View release")) { updates.openReleasePage() }
                            }
                        }
                        Button(L("Rechercher", "Check now")) { updates.check() }
                            .disabled(updates.status == .checking || updates.status == .installing)
                    }
                    Toggle(L("Rechercher automatiquement chaque jour", "Check automatically every day"), isOn: $settings.autoCheckUpdates)
                    if case .available(_, _, let notes?) = updates.status {
                        Text(notes).font(.callout).foregroundStyle(.secondary).lineLimit(6)
                    }
                } else {
                    Text(L("Recherche de mises à jour non configurée (clé NIUpdateFeedURL de Info.plist).", "Update checking not configured (NIUpdateFeedURL key in Info.plist)."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
                }
        .formStyle(.grouped)
    }


    @ViewBuilder
    private var updateStatusText: some View {
        switch updates.status {
        case .idle:
            Text(L("Mises à jour", "Updates"))
        case .checking:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(L("Recherche…", "Checking…"))
            }
        case .upToDate:
            Text(L("Notch Island est à jour.", "Notch Island is up to date.")).foregroundStyle(.green)
        case .available(let version, _, _):
            Text(L("Version \(version) disponible", "Version \(version) available")).foregroundStyle(.orange)
        case .downloading(let progress):
            HStack(spacing: 6) {
                ProgressView(value: progress).frame(width: 90)
                Text(L("Téléchargement…", "Downloading…"))
            }
        case .installing:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(L("Installation…", "Installing…"))
            }
        case .failed(let message):
            Text(message).foregroundStyle(.red).lineLimit(3)
        }
    }

    private func curveLabel(_ v: Double) -> String {
        if v < 0.8 { return L("Longue", "Long") }
        if v > 1.25 { return L("Courte", "Short") }
        return L("Linéaire", "Linear")
    }

    private func addIgnoredApps() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = L("Ignorer", "Ignore")
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            if let bundleID = Bundle(url: url)?.bundleIdentifier, !settings.ignoredApps.contains(bundleID) {
                settings.ignoredApps.append(bundleID)
            }
        }
    }

    static func appName(_ bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    private func updateLoginItem(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = L("Impossible de modifier le lancement automatique : ", "Couldn't change launch at login: ") + error.localizedDescription
        }
    }
}

struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let format: (Double) -> String

    var body: some View {
        HStack {
            Text(title)
            Slider(value: $value, in: range)
            Text(format(value))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 60, alignment: .trailing)
        }
    }
}

/// Aperçu en direct du dégradé (barre de menus schématisée avec l'encoche au centre).
struct GradientPreview: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        GeometryReader { geo in
            let notch = geo.size.width * 0.12
            ZStack {
                LinearGradient(colors: [Color(red: 0.35, green: 0.55, blue: 0.85), Color(red: 0.75, green: 0.5, blue: 0.7)],
                               startPoint: .leading, endPoint: .trailing)
                GradientView(settings: settings, notchWidth: notch)
                    .frame(width: GradientView.barWidth(screenWidth: geo.size.width, notchWidth: notch,
                                                        reach: settings.gradientReach))
                Rectangle().fill(Color.black).frame(width: notch)
            }
        }
        .frame(height: 22)
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}
