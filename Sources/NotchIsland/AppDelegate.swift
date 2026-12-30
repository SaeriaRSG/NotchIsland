import AppKit
import SwiftUI
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let media = MediaMonitor()
    private let privacy = PrivacyMonitor()
    private let battery = BatteryMonitor()
    private let timer = TimerModel()
    private let hud = SystemHUDMonitor()
    private let airpods = AirPodsMonitor()
    private let calendar = CalendarMonitor()
    private let shelf = ShelfModel()
    private let status = SystemStatusMonitor()
    private let metrics = SystemMetricsMonitor()
    private let settings = AppSettings.shared

    private var controllers: [ScreenController] = []
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var gradientMenuItem: NSMenuItem?
    private var islandMenuItem: NSMenuItem?
    private var settingsMenuItem: NSMenuItem?
    private var quitMenuItem: NSMenuItem?
    private var updateMenuItem: NSMenuItem?
    private var themeMenuItem: NSMenuItem?
    private var awakeMenuItem: NSMenuItem?
    private var cancellables = Set<AnyCancellable>()
    private var hotKey: GlobalHotKey?

    func applicationDidFinishLaunching(_ notification: Notification) {
        KeepAwakeController.shared.restoreLidAfterCrash()
        media.start()
        MediaVisibilityMonitor.shared.start(media: media)
        privacy.start()
        battery.start()
        hud.start()
        airpods.start()
        calendar.start()
        status.start()
        metrics.start()

        setupStatusItem()
        rebuildControllers()

        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)

        // Changement de langue : titres du menu et de la fenêtre de réglages.
        settings.$language
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateMenuTitles() }
            .store(in: &cancellables)

        settings.$allScreens
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.scheduleRebuild() }
            .store(in: &cancellables)

        // Raccourci clavier global : ouvre / ferme l'île de l'écran où se trouve la souris.
        let hotKey = GlobalHotKey { [weak self] in self?.toggleIslandFromKeyboard() }
        self.hotKey = hotKey
        settings.$hotKey
            .receive(on: RunLoop.main)
            .sink { [weak self] choice in
                self?.settings.hotKeyFailed = !hotKey.register(choice)
            }
            .store(in: &cancellables)

        // Thème « Couleur de la pochette » : suit la pochette en cours.
        media.$accent
            .receive(on: RunLoop.main)
            .sink { ThemeCenter.shared.artworkAccent = $0 }
            .store(in: &cancellables)

        // Notifications, chaleur et disque.
        settings.$showNotifications
            .receive(on: RunLoop.main)
            .sink { enabled in enabled ? NotificationMonitor.shared.start() : NotificationMonitor.shared.stop() }
            .store(in: &cancellables)
        SystemHealthMonitor.shared.start()
        settings.$diskThreshold
            .dropFirst()
            .debounce(for: .seconds(1), scheduler: RunLoop.main)
            .sink { _ in SystemHealthMonitor.shared.pollDisk() }
            .store(in: &cancellables)
        // Micro : l'état « coupé » est relu à chaque changement ; la fin de l'appel le réactive.
        privacy.$micActive
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { active in
                let mic = MicMuteController.shared
                if active { mic.refresh() } else if mic.isMuted { mic.setMuted(false) }
            }
            .store(in: &cancellables)

        // Nouveaux widgets : chaque moniteur ne tourne que si son réglage est activé.
        settings.$showDownloads
            .receive(on: RunLoop.main)
            .sink { enabled in enabled ? DownloadMonitor.shared.start() : DownloadMonitor.shared.stop() }
            .store(in: &cancellables)
        settings.$showClipboard
            .receive(on: RunLoop.main)
            .sink { enabled in enabled ? ClipboardMonitor.shared.start() : ClipboardMonitor.shared.stop() }
            .store(in: &cancellables)
        settings.$weatherCity
            .debounce(for: .seconds(1), scheduler: RunLoop.main)
            .sink { city in
                if city.trimmingCharacters(in: .whitespaces).isEmpty {
                    WeatherMonitor.shared.stop()
                    WeatherMonitor.shared.refresh()
                } else {
                    WeatherMonitor.shared.start()
                    WeatherMonitor.shared.refresh()
                }
            }
            .store(in: &cancellables)
        settings.$showReminders
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.calendar.requestRemindersIfNeeded() }
            .store(in: &cancellables)

        // Mise à jour disponible : une ligne apparaît dans le menu de la barre de menus.
        UpdateChecker.shared.$status
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateMenuTitles() }
            .store(in: &cancellables)
        UpdateChecker.shared.checkIfDue()
        // Test de bout en bout : --args -NIUpdateAutoInstall YES recherche puis installe sans clic.
        if UserDefaults.standard.bool(forKey: "NIUpdateAutoInstall") {
            let updates = UpdateChecker.shared
            updates.$status
                .receive(on: RunLoop.main)
                .sink { status in if case .available = status { updates.install() } }
                .store(in: &cancellables)
            updates.check()
        }

        if !settings.hasLaunchedBefore {
            settings.hasLaunchedBefore = true
            openSettings()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        media.stop()
        KeepAwakeController.shared.stop()
        // Ne jamais laisser le micro coupé en quittant.
        if MicMuteController.shared.isMuted { MicMuteController.shared.setMuted(false) }
    }

    // MARK: Écrans

    @objc private func screensChanged() { scheduleRebuild() }

    private func scheduleRebuild() {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(rebuildControllers), object: nil)
        perform(#selector(rebuildControllers), with: nil, afterDelay: 0.4)
    }

    @objc private func rebuildControllers() {
        controllers.forEach { $0.teardown() }
        let screens: [NSScreen]
        if settings.allScreens {
            screens = NSScreen.screens
        } else {
            // Par défaut : l'écran qui a une encoche, sinon l'écran principal.
            let notched = NSScreen.screens.first { $0.safeAreaInsets.top > 0 }
            screens = [notched ?? NSScreen.screens.first].compactMap { $0 }
        }
        controllers = screens.map {
            ScreenController(screen: $0, media: media, privacy: privacy, battery: battery, timer: timer,
                             hud: hud, airpods: airpods,
                             calendar: calendar, shelf: shelf, status: status, metrics: metrics)
        }
    }

    private func toggleIslandFromKeyboard() {
        guard settings.islandEnabled else { return }
        let mouse = NSEvent.mouseLocation
        let controller = controllers.first { $0.screen.frame.contains(mouse) } ?? controllers.first
        controller?.model.toggleFromKeyboard()
    }

    // MARK: Barre de menus

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "capsule.fill", accessibilityDescription: "Notch Island")

        let menu = NSMenu()
        menu.delegate = self

        let gradient = NSMenuItem(title: "", action: #selector(toggleGradient), keyEquivalent: "")
        gradient.target = self
        menu.addItem(gradient)
        gradientMenuItem = gradient

        let island = NSMenuItem(title: "Dynamic Island", action: #selector(toggleIsland), keyEquivalent: "")
        island.target = self
        menu.addItem(island)
        islandMenuItem = island

        // Thème de couleur et « rester éveillé », remplis à l'ouverture du menu.
        let themeItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        themeItem.submenu = NSMenu()
        menu.addItem(themeItem)
        themeMenuItem = themeItem

        let awakeItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        awakeItem.submenu = NSMenu()
        menu.addItem(awakeItem)
        awakeMenuItem = awakeItem

        menu.addItem(.separator())

        let update = NSMenuItem(title: "", action: #selector(openUpdate), keyEquivalent: "")
        update.target = self
        update.isHidden = true
        menu.addItem(update)
        updateMenuItem = update

        let prefs = NSMenuItem(title: "", action: #selector(openSettings), keyEquivalent: ",")
        prefs.target = self
        menu.addItem(prefs)
        settingsMenuItem = prefs

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
        quitMenuItem = quit
        updateMenuTitles()

        item.menu = menu
        statusItem = item
    }

    /// Titres du menu dans la langue choisie.
    private func updateMenuTitles() {
        gradientMenuItem?.title = L("Fond de l'encoche", "Notch background")
        islandMenuItem?.title = "Dynamic Island"
        settingsMenuItem?.title = L("Réglages…", "Settings…")
        quitMenuItem?.title = L("Quitter Notch Island", "Quit Notch Island")
        settingsWindow?.title = L("Notch Island — Réglages", "Notch Island — Settings")
        if case .available(let version, _, _) = UpdateChecker.shared.status {
            updateMenuItem?.title = UpdateChecker.shared.canInstall
                ? L("Installer la version \(version)", "Install version \(version)")
                : L("Mise à jour disponible (\(version))…", "Update available (\(version))…")
            updateMenuItem?.isHidden = false
        } else {
            updateMenuItem?.isHidden = true
        }
    }

    @objc private func openUpdate() {
        let updates = UpdateChecker.shared
        if updates.canInstall { updates.install() } else { updates.openReleasePage() }
    }

    func menuWillOpen(_ menu: NSMenu) {
        updateMenuTitles()
        gradientMenuItem?.state = settings.gradientEnabled ? .on : .off
        islandMenuItem?.state = settings.islandEnabled ? .on : .off
        rebuildThemeMenu()
        rebuildAwakeMenu()
    }

    private func rebuildThemeMenu() {
        themeMenuItem?.title = L("Thème", "Theme")
        guard let submenu = themeMenuItem?.submenu else { return }
        submenu.removeAllItems()
        // Matière, puis couleur.
        for material in ThemeMaterial.allCases {
            let item = NSMenuItem(title: material.label, action: #selector(pickThemeMaterial(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = material.rawValue
            item.state = settings.themeMaterial == material ? .on : .off
            submenu.addItem(item)
        }
        submenu.addItem(.separator())
        for tint in ThemeTint.allCases {
            let item = NSMenuItem(title: tint.label, action: #selector(pickThemeTint(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = tint.rawValue
            item.state = settings.themeTint == tint ? .on : .off
            submenu.addItem(item)
        }
    }

    private func rebuildAwakeMenu() {
        let awake = KeepAwakeController.shared
        awakeMenuItem?.title = awake.isActive
            ? L("Rester éveillé : ", "Stay awake: ") + KeepAwakeController.remaining(until: awake.until, now: Date())
            : L("Rester éveillé", "Stay awake")
        awakeMenuItem?.state = awake.isActive ? .on : .off
        guard let submenu = awakeMenuItem?.submenu else { return }
        submenu.removeAllItems()
        for minutes in KeepAwakeController.durations {
            let item = NSMenuItem(title: KeepAwakeController.label(minutes: minutes), action: #selector(pickAwake(_:)), keyEquivalent: "")
            item.target = self
            item.tag = minutes
            submenu.addItem(item)
        }
        submenu.addItem(.separator())
        let lid = NSMenuItem(title: L("Continuer capot fermé", "Keep running with the lid closed"),
                             action: #selector(toggleLidClosed), keyEquivalent: "")
        lid.target = self
        lid.state = awake.lidClosed ? .on : .off
        submenu.addItem(lid)
        if awake.isActive {
            let stop = NSMenuItem(title: L("Arrêter", "Stop"), action: #selector(stopAwake), keyEquivalent: "")
            stop.target = self
            submenu.addItem(stop)
        }
    }

    @objc private func pickThemeMaterial(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let material = ThemeMaterial(rawValue: raw) {
            settings.themeMaterial = material
        }
    }
    @objc private func pickThemeTint(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let tint = ThemeTint(rawValue: raw) { settings.themeTint = tint }
    }
    @objc private func pickAwake(_ sender: NSMenuItem) { KeepAwakeController.shared.start(minutes: sender.tag) }
    @objc private func toggleLidClosed() {
        KeepAwakeController.shared.setLidClosed(!KeepAwakeController.shared.lidClosed)
    }
    @objc private func stopAwake() { KeepAwakeController.shared.stop() }

    @objc private func toggleGradient() { settings.gradientEnabled.toggle() }
    @objc private func toggleIsland() { settings.islandEnabled.toggle() }

    @objc private func openSettings() {
        if settingsWindow == nil {
            let controller = NSHostingController(rootView: SettingsView(hud: hud, calendar: calendar, status: status))
            let window = NSWindow(contentViewController: controller)
            window.title = L("Notch Island — Réglages", "Notch Island — Settings")
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
