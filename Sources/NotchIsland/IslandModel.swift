import AppKit
import Combine

enum IslandState: Equatable {
    case collapsed   // exactement la taille de l'encoche : invisible
    case idle        // infos au repos (heure, batterie…) de part et d'autre de l'encoche
    case compact     // "live activity" : une activité dans la pilule, une seconde dans la bulle
    case expanded    // panneau complet (survol, appui long ou clic)
}

/// Activités en direct, par ordre de priorité (comme sur iPhone : la plus importante occupe la pilule,
/// la suivante la petite bulle à droite).
enum IslandActivity: Equatable {
    case hud          // volume / luminosité (éphémère)
    case notification // message reçu : Messages, Mail, Slack… (éphémère)
    case thermal      // le Mac chauffe (éphémère)
    case diskLow      // espace disque faible (éphémère)
    case charging     // chargeur branché (éphémère)
    case lowBattery   // batterie faible (éphémère)
    case airpods      // écouteurs connectés (éphémère)
    case unlock       // session déverrouillée (éphémère)
    case focus        // mode Concentration activé / désactivé (éphémère)
    case timerDone    // minuteur terminé (éphémère)
    case call         // micro utilisé : appel, visio, dictée…
    case recording    // enregistrement d'écran en cours
    case meeting      // réunion dans moins de 10 minutes
    case charged      // batterie chargée à 100 % (éphémère)
    case downloadDone // téléchargement terminé (éphémère)
    case timer        // minuteur ou chronomètre en cours
    case download     // téléchargement en cours
    case media        // lecture en cours
    case keepAwake    // veille empêchée (durée restante)
    case camera       // caméra seule
    case shelf        // fichiers posés sur l'étagère
}

@MainActor
final class IslandModel: ObservableObject {
    let geometry: NotchGeometry
    let media: MediaMonitor
    let privacy: PrivacyMonitor
    let battery: BatteryMonitor
    let timer: TimerModel
    let hud: SystemHUDMonitor
    let airpods: AirPodsMonitor
    let calendar: CalendarMonitor
    let shelf: ShelfModel
    let status: SystemStatusMonitor
    let metrics: SystemMetricsMonitor
    let settings = AppSettings.shared
    let downloads = DownloadMonitor.shared
    let weather = WeatherMonitor.shared
    let clipboard = ClipboardMonitor.shared
    let notifications = NotificationMonitor.shared
    let health = SystemHealthMonitor.shared
    let keepAwake = KeepAwakeController.shared
    let micMute = MicMuteController.shared
    let mediaVisibility = MediaVisibilityMonitor.shared
    let search = SearchModel()

    @Published private(set) var isExpanded = false
    @Published private(set) var isHovering = false
    /// Ouverte au clavier : reste ouverte même si la souris n'est pas dessus.
    @Published private(set) var isPinned = false
    /// Écran sans encoche : l'île est sortie parce que la souris a touché le haut de l'écran.
    @Published private(set) var edgeRevealed = false
    private var edgeLeaveStart: Date?
    @Published private(set) var chargingFlash = false
    @Published private(set) var timerDoneFlash = false
    @Published private(set) var hudFlash: HUDEvent?
    @Published private(set) var lowBatteryFlash = false
    @Published private(set) var airpodsFlash: AirPodsInfo?
    @Published private(set) var unlockFlash = false
    @Published private(set) var focusFlash = false
    @Published private(set) var chargedFlash = false
    @Published private(set) var downloadDoneFlash: String?
    @Published private(set) var notificationFlash: NotificationInfo?
    /// Dernière notification, gardée une minute dans le panneau étendu.
    @Published private(set) var recentNotification: NotificationInfo?
    @Published private(set) var thermalFlash = false
    @Published private(set) var diskFlash = false

    private var hoverStart: Date?
    private var leaveStart: Date?
    private var chargingTask: Task<Void, Never>?
    private var timerDoneTask: Task<Void, Never>?
    private var hudTask: Task<Void, Never>?
    private var lowBatteryTask: Task<Void, Never>?
    private var airpodsTask: Task<Void, Never>?
    private var unlockTask: Task<Void, Never>?
    private var focusTask: Task<Void, Never>?
    private var chargedTask: Task<Void, Never>?
    private var downloadDoneTask: Task<Void, Never>?
    private var notificationTask: Task<Void, Never>?
    private var recentNotificationTask: Task<Void, Never>?
    private var thermalTask: Task<Void, Never>?
    private var diskTask: Task<Void, Never>?
    private var peekTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()

    init(geometry: NotchGeometry, media: MediaMonitor, privacy: PrivacyMonitor,
         battery: BatteryMonitor, timer: TimerModel, hud: SystemHUDMonitor, airpods: AirPodsMonitor,
         calendar: CalendarMonitor, shelf: ShelfModel, status: SystemStatusMonitor,
         metrics: SystemMetricsMonitor) {
        self.geometry = geometry
        self.media = media
        self.privacy = privacy
        self.battery = battery
        self.timer = timer
        self.hud = hud
        self.airpods = airpods
        self.calendar = calendar
        self.shelf = shelf
        self.status = status
        self.metrics = metrics
        // L'état de l'île dépend aussi de ces sources : on relaie leurs changements à la vue.
        Publishers.MergeMany(calendar.objectWillChange, shelf.objectWillChange, status.objectWillChange,
                             metrics.objectWillChange, airpods.objectWillChange,
                             downloads.objectWillChange, weather.objectWillChange, clipboard.objectWillChange,
                             health.objectWillChange, keepAwake.objectWillChange, micMute.objectWillChange,
                             mediaVisibility.objectWillChange, search.objectWillChange)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        search.onClose = { [weak self] in self?.collapse() }
        status.$unlockEvent
            .compactMap { $0 }
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.flashUnlock() }
            .store(in: &cancellables)
        status.$focusEvent
            .compactMap { $0 }
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.flashFocus() }
            .store(in: &cancellables)
        battery.$plugEvent
            .compactMap { $0 }
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.flashCharging() }
            .store(in: &cancellables)
        timer.$finishedAt
            .compactMap { $0 }
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.flashTimerDone() }
            .store(in: &cancellables)
        hud.$event
            .compactMap { $0 }
            .receive(on: RunLoop.main)
            .sink { [weak self] event in self?.flashHUD(event) }
            .store(in: &cancellables)
        battery.$fullChargeEvent
            .compactMap { $0 }
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.settings.showFullCharge else { return }
                self.chargedTask = self.flash(\.chargedFlash, value: true, reset: false, seconds: 4, task: self.chargedTask)
            }
            .store(in: &cancellables)
        downloads.$finished
            .compactMap { $0 }
            .receive(on: RunLoop.main)
            .sink { [weak self] done in
                guard let self, self.settings.showDownloads else { return }
                self.downloadDoneTask = self.flash(\.downloadDoneFlash, value: done.name, reset: nil, seconds: 4,
                                                   task: self.downloadDoneTask)
            }
            .store(in: &cancellables)
        notifications.$latest
            .compactMap { $0 }
            .receive(on: RunLoop.main)
            .sink { [weak self] info in self?.showNotification(info) }
            .store(in: &cancellables)
        health.$thermalEvent
            .compactMap { $0 }
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.settings.showThermal else { return }
                self.thermalTask = self.flash(\.thermalFlash, value: true, reset: false, seconds: 5, task: self.thermalTask)
            }
            .store(in: &cancellables)
        health.$diskEvent
            .compactMap { $0 }
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.settings.showDiskAlert else { return }
                self.diskTask = self.flash(\.diskFlash, value: true, reset: false, seconds: 6, task: self.diskTask)
            }
            .store(in: &cancellables)
        battery.$lowBatteryEvent
            .compactMap { $0 }
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.flashLowBattery() }
            .store(in: &cancellables)
        airpods.$lastConnection
            .compactMap { $0 }
            .receive(on: RunLoop.main)
            .sink { [weak self] info in self?.flashAirPods(info) }
            .store(in: &cancellables)
    }

    // MARK: Forme

    /// Rayon des "oreilles" concaves en haut qui fondent l'île dans la barre de menus.
    var earRadius: CGFloat {
        if settings.notchStyle.usesMeltedEars { return CGFloat(settings.earSize) }
        return 8
    }

    /// Une info au repos (heure, batterie…) est réglée et a quelque chose à afficher.
    var showsIdleInfo: Bool { isIdleInfoVisible(settings.idleLeft) || isIdleInfoVisible(settings.idleRight) }

    func isIdleInfoVisible(_ info: IdleInfo) -> Bool {
        switch info {
        case .none: return false
        case .battery: return battery.hasBattery
        case .airpods: return airpods.connected != nil
        case .meeting: return calendar.nextMeeting != nil
        case .weather: return weather.current != nil
        case .reminders: return !calendar.dueReminders.isEmpty
        case .clock, .date, .cpu, .memory, .disk: return true
        }
    }

    var sideWidth: CGFloat { geometry.notchHeight + 22 }

    // MARK: Activités

    // Une activité en cours s'affiche toujours. Les cases des réglages ne masquent
    // que les éléments "au repos" (boutons du minuteur, ligne caméra/micro, etc.).
    /// Apps qui utilisent le micro, sans celles ignorées dans les réglages.
    var visibleMicApps: [MicApp] {
        privacy.micApps.filter { app in !(app.bundleID.map(settings.ignoredApps.contains) ?? false) }
    }
    /// App affichée pour l'appel en cours.
    var callApp: MicApp? { visibleMicApps.first }
    /// La lecture en cours vient d'une app ignorée.
    var mediaIgnored: Bool { media.sourceBundleID.map(settings.ignoredApps.contains) ?? false }

    var showsCall: Bool { privacy.micActive && (privacy.micApps.isEmpty || !visibleMicApps.isEmpty) }
    var showsCamera: Bool { privacy.cameraActive }
    /// Pilule de lecture : masquée quand la vidéo est déjà à l'écran (le panneau étendu garde ses commandes).
    var showsPlaying: Bool {
        media.isPlaying && media.track != nil && !mediaIgnored && !mediaVisibility.isOnScreen
    }
    var showsTimer: Bool { timer.isActive }
    var showsDownload: Bool { settings.showDownloads && !downloads.active.isEmpty }

    var activities: [IslandActivity] {
        var list: [IslandActivity] = []
        if hudFlash != nil { list.append(.hud) }
        if notificationFlash != nil { list.append(.notification) }
        if thermalFlash { list.append(.thermal) }
        if diskFlash { list.append(.diskLow) }
        if chargingFlash { list.append(.charging) }
        if lowBatteryFlash { list.append(.lowBattery) }
        if airpodsFlash != nil { list.append(.airpods) }
        if unlockFlash { list.append(.unlock) }
        if focusFlash { list.append(.focus) }
        if timerDoneFlash { list.append(.timerDone) }
        if chargedFlash { list.append(.charged) }
        if downloadDoneFlash != nil { list.append(.downloadDone) }
        if status.recordingSince != nil { list.append(.recording) }
        if meetingIsSoon { list.append(.meeting) }
        if showsTimer { list.append(.timer) }
        if showsDownload { list.append(.download) }
        if showsPlaying { list.append(.media) }
        if !shelf.items.isEmpty { list.append(.shelf) }
        if keepAwake.isActive { list.append(.keepAwake) }
        return list
    }

    var primaryActivity: IslandActivity? { activities.first }
    var secondaryActivity: IslandActivity? { activities.count > 1 ? activities[1] : nil }

    var state: IslandState {
        if isExpanded { return .expanded }
        if !activities.isEmpty { return .compact }
        if showsIdleInfo { return .idle }
        // Caméra / micro seuls : pilule compacte avec les seuls points, sans rien déloger.
        return showsPrivacyDots ? .compact : .collapsed
    }

    // MARK: Contenu du panneau étendu (partagé avec la vue pour que la hauteur corresponde)

    /// Caméra et micro ne sont plus des activités : seulement des points vert / orange dans l'île.
    var showsCallCard: Bool { false }
    var showsPrivacyDots: Bool { showsCall || showsCamera }
    var showsAirPodsCard: Bool { airpodsFlash != nil }

    /// Réunion dans moins de 10 minutes (ou commencée depuis moins de 5).
    var meetingIsSoon: Bool {
        guard let meeting = calendar.nextMeeting else { return false }
        let delay = meeting.start.timeIntervalSinceNow
        return delay <= 600 && delay >= -300
    }
    var showsMeetingCard: Bool {
        guard let meeting = calendar.nextMeeting else { return false }
        return meetingIsSoon || (settings.showCalendar && Calendar.current.isDateInToday(meeting.start))
    }
    var showsShelfRow: Bool { settings.showShelf && (!shelf.items.isEmpty || shelf.isDragging) }
    var showsMediaPanel: Bool { media.track != nil && !mediaIgnored }
    var showsMediaPlaceholder: Bool { settings.showMedia && !showsMediaPanel && !showsCallCard && !showsTimer }
    var showsTimerCard: Bool { showsTimer }
    var showsTimerToolbar: Bool { settings.showTimer && !timer.isActive }
    var showsPrivacyRow: Bool { settings.showPrivacy || showsPrivacyDots }
    var showsDownloadCard: Bool { showsDownload }
    var showsReminderCard: Bool { settings.showReminders && !calendar.dueReminders.isEmpty }
    var showsClipboardRow: Bool { settings.showClipboard && !clipboard.items.isEmpty }
    var showsNotificationCard: Bool { settings.showNotifications && recentNotification != nil }
    var showsSearchBar: Bool { settings.showSearch }
    /// Recherche en cours : le panneau ne garde que la barre et ses résultats, l'île se resserre autour.
    var searchMode: Bool { showsSearchBar && search.isActive && !search.trimmedQuery.isEmpty }
    /// Hauteur de la liste des résultats (ou de la ligne « Aucun résultat »).
    var searchResultsHeight: CGFloat {
        search.results.isEmpty ? Self.searchEmptyHeight : CGFloat(search.results.count) * Self.searchRowHeight
    }
    /// Ligne système : empêcher la veille, couper le micro, chaleur, disque.
    var showsSystemRow: Bool { true }

    static let callCardHeight: CGFloat = 44
    static let airpodsCardHeight: CGFloat = 44
    static let meetingCardHeight: CGFloat = 44
    static let shelfRowHeight: CGFloat = 58
    static let mediaPanelHeight: CGFloat = 132
    static let placeholderHeight: CGFloat = 44
    static let timerCardHeight: CGFloat = 44
    static let toolbarHeight: CGFloat = 28
    static let privacyRowHeight: CGFloat = 18
    static let downloadCardHeight: CGFloat = 44
    static let reminderCardHeight: CGFloat = 44
    static let clipboardRowHeight: CGFloat = 26
    static let notificationCardHeight: CGFloat = 52
    static let systemRowHeight: CGFloat = 26
    static let searchBarHeight: CGFloat = 28
    static let searchRowHeight: CGFloat = 36
    static let searchEmptyHeight: CGFloat = 30
    static let spacing: CGFloat = 10
    static let bottomPadding: CGFloat = 14

    // MARK: Tailles

    func size(for state: IslandState) -> CGSize {
        let ears = earRadius * 2
        switch state {
        case .collapsed:
            // Une marge de 2 pt garantit que l'encoche physique reste toujours couverte.
            return CGSize(width: geometry.notchWidth + ears + 2,
                          height: geometry.notchHeight + max(1, CGFloat(settings.notchCoverMargin)))
        case .compact, .idle:
            // Marge réglable (0 par défaut, 1 pt sur MacBook Air) : là où macOS sous-estime la hauteur de
            // l'encoche, celle-ci dépasserait d'un pixel sous les ailes de la pilule.
            return CGSize(width: geometry.notchWidth + ears + sideWidth * 2,
                          height: geometry.notchHeight + (geometry.hasNotch ? CGFloat(settings.notchCoverMargin) : 0))
        case .expanded:
            let width = max(CGFloat(settings.expandedWidth), geometry.notchWidth + 160)
            var height = geometry.notchHeight + Self.bottomPadding
            let s = Self.spacing
            if searchMode {
                return CGSize(width: width + ears, height: height + Self.searchBarHeight + s + searchResultsHeight + s)
            }
            if showsSearchBar { height += Self.searchBarHeight + s }
            if showsAirPodsCard { height += Self.airpodsCardHeight + s }
            if showsCallCard { height += Self.callCardHeight + s }
            if showsMeetingCard { height += Self.meetingCardHeight + s }
            if showsMediaPanel { height += Self.mediaPanelHeight + s }
            if showsMediaPlaceholder { height += Self.placeholderHeight + s }
            if showsTimerCard { height += Self.timerCardHeight + s }
            if showsTimerToolbar { height += Self.toolbarHeight + s }
            if showsShelfRow { height += Self.shelfRowHeight + s }
            if showsPrivacyRow { height += Self.privacyRowHeight + s }
            if showsDownloadCard { height += Self.downloadCardHeight + s }
            if showsReminderCard { height += Self.reminderCardHeight + s }
            if showsClipboardRow { height += Self.clipboardRowHeight + s }
            if showsNotificationCard { height += Self.notificationCardHeight + s }
            if showsSystemRow { height += Self.systemRowHeight + s }
            return CGSize(width: width + ears, height: height)
        }
    }

    /// Bulle ronde de l'activité secondaire, à droite de la pilule.
    var bubbleDiameter: CGFloat { geometry.notchHeight - 2 }
    static let bubbleGap: CGFloat = 7

    /// Décalage horizontal du centre de la bulle par rapport au centre de l'île.
    var bubbleOffset: CGFloat {
        size(for: .compact).width / 2 + Self.bubbleGap + bubbleDiameter / 2
    }

    var showsBubble: Bool { state == .compact && secondaryActivity != nil }

    /// Taille maximale possible (pour dimensionner la fenêtre une fois pour toutes).
    var maxSize: CGSize {
        let expanded = size(for: .expanded)
        let compactWithBubble = (bubbleOffset + bubbleDiameter / 2) * 2
        let s = Self.spacing
        let tallest = geometry.notchHeight + Self.bottomPadding
            + Self.airpodsCardHeight + s + Self.meetingCardHeight + s + Self.shelfRowHeight + s
            + Self.callCardHeight + s + Self.mediaPanelHeight + s + Self.timerCardHeight + s
            + Self.toolbarHeight + s + Self.privacyRowHeight + s
            + Self.downloadCardHeight + s + Self.reminderCardHeight + s + Self.clipboardRowHeight + s
            + Self.notificationCardHeight + s + Self.systemRowHeight + s + Self.searchBarHeight + s
        return CGSize(width: max(max(expanded.width, compactWithBubble), 600) + 60, height: tallest)
    }

    /// Zones cliquables (coordonnées relatives au centre-haut de l'écran) pour le suivi de la souris.
    func hitRects(screenFrame frame: CGRect) -> [CGRect] {
        let size = size(for: state)
        var rects = [CGRect(x: frame.midX - size.width / 2, y: frame.maxY - size.height,
                            width: size.width, height: size.height + 2)]
        if state == .expanded { rects[0] = rects[0].insetBy(dx: -8, dy: -8) }
        // Glisser-déposer en cours : grande zone d'accueil autour de l'encoche.
        if shelf.isDragging && settings.showShelf {
            let width = max(size.width, 420)
            rects.append(CGRect(x: frame.midX - width / 2 - 40, y: frame.maxY - 160, width: width + 80, height: 162))
        }
        if showsBubble {
            let d = bubbleDiameter
            rects.append(CGRect(x: frame.midX + bubbleOffset - d / 2 - 3, y: frame.maxY - d - 4,
                                width: d + 6, height: d + 6))
        }
        return rects
    }

    // MARK: Écran sans encoche : île cachée jusqu'au bord

    /// Sur un écran sans encoche, l'île reste hors de vue (jeu ou film en plein écran sur un téléviseur)
    /// tant que la souris ne vient pas se plaquer contre le haut de l'écran, là où serait l'encoche.
    var hidesUntilEdge: Bool { !geometry.hasNotch && settings.hideWithoutNotch }

    /// Île rangée hors de l'écran. Le volume et la luminosité restent visibles : on vient d'appuyer sur une touche.
    var isTuckedAway: Bool { hidesUntilEdge && !edgeRevealed && !isExpanded && hudFlash == nil }

    /// Bande du haut de l'écran qui fait sortir l'île, centrée comme une encoche.
    static func revealZone(screenFrame frame: CGRect) -> CGRect {
        CGRect(x: frame.midX - 110, y: frame.maxY - 2, width: 220, height: 4)
    }

    /// `touching` : souris contre le bord ; `inside` : souris sur l'île déjà sortie.
    func handleEdge(touching: Bool, inside: Bool, now: Date = Date()) {
        guard hidesUntilEdge else {
            if edgeRevealed { edgeRevealed = false }
            edgeLeaveStart = nil
            return
        }
        if touching || isExpanded || isPinned || (edgeRevealed && inside) {
            edgeLeaveStart = nil
            if !edgeRevealed { edgeRevealed = true }
        } else if edgeRevealed {
            // Petit délai avant de la ranger, pour ne pas la perdre en effleurant le bord.
            if let start = edgeLeaveStart {
                if now.timeIntervalSince(start) > 0.6 { edgeRevealed = false; edgeLeaveStart = nil }
            } else {
                edgeLeaveStart = now
            }
        }
    }

    // MARK: Interaction

    func handleMouse(inside: Bool) {
        let now = Date()
        if inside {
            leaveStart = nil
            // La souris a rejoint l'île ouverte au clavier : elle se refermera normalement en la quittant.
            if isPinned { isPinned = false }
            if !isHovering { isHovering = true; hoverStart = now }
            let draggingFile = shelf.isDragging && settings.showShelf
            if draggingFile && !isExpanded {
                expand()
            } else if settings.expandOnHover, !isExpanded, let start = hoverStart,
                      now.timeIntervalSince(start) >= settings.hoverDelay {
                expand()
            }
        } else {
            hoverStart = nil
            if isHovering { isHovering = false }
            // Tant que le curseur est dans la barre de recherche, quitter l'île ne la referme pas.
            if isExpanded && !isPinned && !search.isActive {
                if let start = leaveStart {
                    if now.timeIntervalSince(start) > 0.3 { collapse() }
                } else {
                    leaveStart = now
                }
            }
        }
    }

    /// Clic court sur la pilule : ouvre l'app de l'activité (comme un toucher sur iPhone).
    func tapPill() {
        if state == .compact, let activity = primaryActivity {
            open(activity)
        } else if state != .expanded {
            expand()
        }
    }

    func tapBubble() {
        if let activity = secondaryActivity { open(activity) }
    }

    func open(_ activity: IslandActivity) {
        switch activity {
        case .media:
            if let bundleID = media.sourceBundleID { Self.openApp(bundleID: bundleID) } else { expand() }
        case .call, .camera:
            if let bundleID = callApp?.bundleID { Self.openApp(bundleID: bundleID) } else { expand() }
        case .meeting:
            if let url = calendar.nextMeeting?.joinURL {
                NSWorkspace.shared.open(url)
            } else {
                Self.openApp(bundleID: "com.apple.iCal")
            }
        case .notification:
            if let info = notificationFlash ?? recentNotification { Self.openApp(bundleID: info.bundleID) }
        case .thermal:
            Self.openApp(bundleID: "com.apple.ActivityMonitor")
        case .diskLow:
            if let url = URL(string: "x-apple.systempreferences:com.apple.settings.Storage") { NSWorkspace.shared.open(url) }
        case .keepAwake:
            expand()
        case .downloadDone:
            if let done = downloads.finished { NSWorkspace.shared.activateFileViewerSelecting([done.url]) }
        case .download:
            if let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first {
                NSWorkspace.shared.open(folder)
            }
        case .timer, .timerDone, .charging, .charged, .lowBattery, .airpods, .shelf, .focus:
            expand()
        case .hud, .unlock, .recording:
            break
        }
    }

    static func openApp(bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration, completionHandler: nil)
    }

    func expand() {
        guard !isExpanded else { return }
        isExpanded = true
        if settings.haptics {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }

    /// Raccourci clavier global : ouvre l'île (sans dépendre de la souris) ou la referme.
    func toggleFromKeyboard() {
        if isExpanded {
            collapse()
        } else {
            expand()
            isPinned = true
            // Ouverte au clavier : le curseur est déjà dans la barre, il n'y a plus qu'à taper.
            beginSearch()
        }
    }

    /// Place le curseur dans la barre de recherche (clic sur la barre ou raccourci clavier).
    func beginSearch() {
        guard showsSearchBar else { return }
        expand()
        search.begin()
    }

    func collapse() {
        search.end()
        guard isExpanded else { return }
        isExpanded = false
        isPinned = false
        leaveStart = nil
    }

    // MARK: Alertes éphémères

    private func showNotification(_ info: NotificationInfo) {
        guard settings.showNotifications else { return }
        notificationTask = flash(\.notificationFlash, value: info, reset: nil, seconds: 6, task: notificationTask)
        recentNotificationTask = flash(\.recentNotification, value: info, reset: nil, seconds: 60, task: recentNotificationTask)
        if settings.haptics {
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        }
        // Aperçu : l'île s'ouvre quelques secondes, puis se referme si personne n'y touche.
        if settings.notificationExpand && !isExpanded {
            expand()
            isPinned = true
            peekTask?.cancel()
            peekTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 4_500_000_000)
                guard !Task.isCancelled, let self, self.isPinned else { return }
                self.collapse()
            }
        }
    }

    func dismissNotification() {
        recentNotificationTask?.cancel()
        recentNotification = nil
        notificationFlash = nil
    }

    /// Affiche une alerte pendant `seconds` secondes puis la remet à `reset`.
    private func flash<T>(_ keyPath: ReferenceWritableKeyPath<IslandModel, T>, value: T, reset: T,
                          seconds: Double, task: Task<Void, Never>?) -> Task<Void, Never> {
        task?.cancel()
        self[keyPath: keyPath] = value
        return Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?[keyPath: keyPath] = reset
        }
    }

    private func flashCharging() {
        chargingTask?.cancel()
        chargingFlash = true
        chargingTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled else { return }
            self?.chargingFlash = false
        }
    }

    private func flashHUD(_ event: HUDEvent) {
        hudTask?.cancel()
        hudFlash = event
        hudTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            guard !Task.isCancelled else { return }
            self?.hudFlash = nil
        }
    }

    private func flashLowBattery() {
        lowBatteryTask?.cancel()
        lowBatteryFlash = true
        lowBatteryTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { return }
            self?.lowBatteryFlash = false
        }
    }

    private func flashAirPods(_ info: AirPodsInfo) {
        airpodsTask?.cancel()
        airpodsFlash = info
        if settings.haptics {
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        }
        airpodsTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            self?.airpodsFlash = nil
        }
    }

    private func flashUnlock() {
        unlockTask?.cancel()
        unlockFlash = true
        unlockTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            self?.unlockFlash = false
        }
    }

    private func flashFocus() {
        focusTask?.cancel()
        focusFlash = true
        focusTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard !Task.isCancelled else { return }
            self?.focusFlash = false
        }
    }

    private func flashTimerDone() {
        timerDoneTask?.cancel()
        timerDoneFlash = true
        timerDoneTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { return }
            self?.timerDoneFlash = false
        }
    }
}
