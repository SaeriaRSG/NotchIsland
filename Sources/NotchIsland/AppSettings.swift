import Foundation
import Combine

enum GradientPlacement: String, CaseIterable, Identifiable {
    case aboveWindows
    case behindWindows

    var id: String { rawValue }
    var label: String {
        switch self {
        case .aboveWindows: return L("Au-dessus des fenêtres", "Above windows")
        case .behindWindows: return L("Derrière les fenêtres", "Behind windows")
        }
    }
}

enum NotchStyle: String, CaseIterable, Identifiable {
    case gradient       // dégradé horizontal de part et d'autre de l'encoche
    case verticalGradient // dégradé vertical depuis le haut de l'écran
    case bezel          // barre noire pleine + coins arrondis (bord d'écran virtuel)
    case glass          // bande verre fumé
    case melted         // encoche fondue (arrondis concaves)

    var id: String { rawValue }

    var label: String {
        switch self {
        case .gradient: return L("Dégradé horizontal", "Horizontal gradient")
        case .verticalGradient: return L("Dégradé vertical", "Vertical gradient")
        case .bezel: return L("Bord d'écran virtuel", "Virtual bezel")
        case .glass: return L("Verre fumé", "Smoked glass")
        case .melted: return L("Encoche fondue", "Melted notch")
        }
    }

    var detail: String {
        switch self {
        case .gradient: return L("Noir plein contre l'encoche, qui s'estompe vers les côtés.", "Solid black next to the notch, fading out towards the sides.")
        case .verticalGradient: return L("Noir plein en haut de l'écran, qui s'estompe vers le bas sur toute la largeur.", "Solid black at the top of the screen, fading downwards across the full width.")
        case .bezel: return L("Barre de menus noire et coins arrondis dessous : l'écran semble commencer sous la barre.", "Black menu bar with rounded corners below it: the screen seems to start under the bar.")
        case .glass: return L("Bande sombre translucide et floutée sur toute la largeur, façon Liquid Glass.", "Dark, blurred translucent band across the full width, Liquid Glass style.")
        case .melted: return L("Seulement l'encoche, adoucie par deux arrondis concaves qui la fondent dans la barre.", "Just the notch, softened by two concave curves that blend it into the bar.")
        }
    }

    /// Le style dessine un fond sur la barre de menus (fenêtre séparée de l'île).
    var usesBackdrop: Bool { self == .gradient || self == .verticalGradient || self == .bezel || self == .glass }
    /// Le style utilise les réglages de dégradé (Jusqu'où, Zone pleine, Échelle du fondu, Opacité).
    var usesGradientSettings: Bool { self == .gradient || self == .verticalGradient }
    /// Arrondis concaves réglables au sommet de l'île.
    var usesMeltedEars: Bool { self == .melted }
}

/// Information affichée de part et d'autre de l'encoche quand aucune activité n'est en cours.
enum IdleInfo: String, CaseIterable, Identifiable {
    case none, clock, date, battery, airpods, meeting, cpu, memory, weather, reminders, disk

    var id: String { rawValue }
    var label: String {
        switch self {
        case .none: return L("Rien", "Nothing")
        case .clock: return L("Heure", "Time")
        case .date: return L("Date", "Date")
        case .battery: return L("Batterie", "Battery")
        case .airpods: return L("Batterie des AirPods", "AirPods battery")
        case .meeting: return L("Prochaine réunion", "Next meeting")
        case .cpu: return L("Processeur", "CPU")
        case .memory: return L("Mémoire", "Memory")
        case .weather: return L("Météo", "Weather")
        case .reminders: return L("Rappels du jour", "Today's reminders")
        case .disk: return L("Disque utilisé", "Disk used")
        }
    }
}

/// Dégradé vertical du verre fumé.
enum GlassFade: String, CaseIterable, Identifiable {
    case none        // bande uniforme
    case fadeDown    // sombre en haut, s'efface vers le bas
    case fadeUp      // inversé : sombre en bas, s'efface vers le haut

    var id: String { rawValue }
    var label: String {
        switch self {
        case .none: return L("Uniforme", "Uniform")
        case .fadeDown: return L("Sombre en haut, s'efface vers le bas", "Dark at the top, fading downwards")
        case .fadeUp: return L("Inversé : sombre en bas, s'efface vers le haut", "Reversed: dark at the bottom, fading upwards")
        }
    }
}

/// Réglages persistés dans UserDefaults. Chaque modification est appliquée en direct.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let defaults = UserDefaults.standard

    // MARK: Style
    @Published var notchStyle: NotchStyle { didSet { defaults.set(notchStyle.rawValue, forKey: Keys.notchStyle) } }
    /// A : rayon des coins arrondis sous la barre.
    @Published var bezelRadius: Double { didSet { defaults.set(bezelRadius, forKey: Keys.bezelRadius) } }
    /// C : teinte sombre ajoutée au flou (0…1).
    @Published var glassTint: Double { didSet { defaults.set(glassTint, forKey: Keys.glassTint) } }
    /// C : fondu horizontal du verre fumé (et son sens).
    @Published var glassFade: GlassFade { didSet { defaults.set(glassFade.rawValue, forKey: Keys.glassFade) } }
    /// D / B+D : taille des arrondis concaves.
    @Published var earSize: Double { didSet { defaults.set(earSize, forKey: Keys.earSize) } }
    /// B / B+D : informations affichées au repos.
    @Published var idleLeft: IdleInfo { didSet { defaults.set(idleLeft.rawValue, forKey: Keys.idleLeft) } }
    @Published var idleRight: IdleInfo { didSet { defaults.set(idleRight.rawValue, forKey: Keys.idleRight) } }

    // MARK: Notifications
    @Published var showNotifications: Bool { didSet { defaults.set(showNotifications, forKey: Keys.showNotifications) } }
    /// Apps dont les notifications apparaissent dans l'île (identifiants).
    @Published var notificationApps: [String] { didSet { defaults.set(notificationApps, forKey: Keys.notificationApps) } }
    @Published var notificationAllApps: Bool { didSet { defaults.set(notificationAllApps, forKey: Keys.notificationAllApps) } }
    /// Afficher le texte du message (sinon seulement l'app et l'expéditeur).
    @Published var notificationShowContent: Bool { didSet { defaults.set(notificationShowContent, forKey: Keys.notificationShowContent) } }
    /// Ouvrir l'île quelques secondes à chaque notification.
    @Published var notificationExpand: Bool { didSet { defaults.set(notificationExpand, forKey: Keys.notificationExpand) } }

    // MARK: Système
    @Published var showThermal: Bool { didSet { defaults.set(showThermal, forKey: Keys.showThermal) } }
    @Published var showDiskAlert: Bool { didSet { defaults.set(showDiskAlert, forKey: Keys.showDiskAlert) } }
    /// Seuil d'alerte d'espace disque libre (0…1).
    @Published var diskThreshold: Double { didSet { defaults.set(diskThreshold, forKey: Keys.diskThreshold) } }

    // MARK: Thème (matière + couleur)
    @Published var themeMaterial: ThemeMaterial { didSet { defaults.set(themeMaterial.rawValue, forKey: Keys.themeMaterial) } }
    @Published var themeTint: ThemeTint { didSet { defaults.set(themeTint.rawValue, forKey: Keys.themeTint) } }
    /// Force de la couleur (0 = aucune, 1 = couleur franche loin de l'encoche).
    @Published var themeIntensity: Double { didSet { defaults.set(themeIntensity, forKey: Keys.themeIntensity) } }
    /// Transparence du verre (0 = dépoli complet, 1 = on voit net à travers).
    @Published var themeGlassSeeThrough: Double { didSet { defaults.set(themeGlassSeeThrough, forKey: Keys.themeGlassSeeThrough) } }
    /// Épaisseur du verre dépoli (matières standard d'Apple).
    @Published var themeFrostThickness: FrostThickness { didSet { defaults.set(themeFrostThickness.rawValue, forKey: Keys.themeFrostThickness) } }
    /// Teinte sombre du verre loin de l'encoche (0 = aucune, 1 = noir).
    @Published var themeGlassDim: Double { didSet { defaults.set(themeGlassDim, forKey: Keys.themeGlassDim) } }
    /// Contour lumineux de l'île (0 = aucun, 1 = vif avec halo), hors encoche.
    @Published var themeOutline: Double { didSet { defaults.set(themeOutline, forKey: Keys.themeOutline) } }
    /// Fondu vers le noir autour de l'encoche : hauteur sous l'encoche, et largeur de chaque côté (1 = normales).
    @Published var themeFade: Double { didSet { defaults.set(themeFade, forKey: Keys.themeFade) } }
    @Published var themeFadeWidth: Double { didSet { defaults.set(themeFadeWidth, forKey: Keys.themeFadeWidth) } }
    /// Hauteur (en points depuis le haut de l'écran) sur laquelle le contour lumineux s'efface.
    @Published var themeOutlineFade: Double { didSet { defaults.set(themeOutlineFade, forKey: Keys.themeOutlineFade) } }
    /// Couleurs de la couleur « Personnalisée », en hexadécimal.
    @Published var themeCustomHex: String { didSet { defaults.set(themeCustomHex, forKey: Keys.themeCustomHex) } }
    @Published var themeCustomHex2: String { didSet { defaults.set(themeCustomHex2, forKey: Keys.themeCustomHex2) } }
    /// L'île reste noire tant qu'elle est repliée (même avec une info ou une activité) ; le thème n'apparaît
    /// qu'à l'ouverture.
    @Published var themeExpandedOnly: Bool { didSet { defaults.set(themeExpandedOnly, forKey: Keys.themeExpandedOnly) } }
    /// Le thème habille aussi le fond de la barre de menus.
    @Published var themeBackdrop: Bool { didSet { defaults.set(themeBackdrop, forKey: Keys.themeBackdrop) } }

    /// Retour au noir classique, réglages du thème remis à leurs valeurs d'origine.
    func resetTheme() {
        themeMaterial = .matte
        themeTint = .none
        themeIntensity = 0.6
        themeGlassSeeThrough = 0.3
        themeGlassDim = 0.4
        themeFrostThickness = .regular
        themeOutline = 0
        themeFade = 1
        themeFadeWidth = 1
        themeOutlineFade = 60
        themeBackdrop = true
        themeExpandedOnly = false
    }

    // MARK: Dégradé
    @Published var gradientEnabled: Bool { didSet { defaults.set(gradientEnabled, forKey: Keys.gradientEnabled) } }
    /// Portée du dégradé de chaque côté de l'encoche (0 = rien, 1 = jusqu'au bord de l'écran).
    @Published var gradientReach: Double { didSet { defaults.set(gradientReach, forKey: Keys.gradientReach) } }
    /// Part de la portée qui reste noire pleine avant que le fondu commence (0…1).
    @Published var gradientSolid: Double { didSet { defaults.set(gradientSolid, forKey: Keys.gradientSolid) } }
    /// Échelle du fondu : < 1 = le noir tient longtemps puis chute, > 1 = s'estompe vite près de l'encoche.
    @Published var gradientCurve: Double { didSet { defaults.set(gradientCurve, forKey: Keys.gradientCurve) } }
    /// Opacité maximale du noir (0…1).
    @Published var gradientIntensity: Double { didSet { defaults.set(gradientIntensity, forKey: Keys.gradientIntensity) } }
    /// Inverser le sens des dégradés horizontal et vertical.
    @Published var gradientReversed: Bool { didSet { defaults.set(gradientReversed, forKey: Keys.gradientReversed) } }
    @Published var gradientPlacement: GradientPlacement { didSet { defaults.set(gradientPlacement.rawValue, forKey: Keys.gradientPlacement) } }

    // MARK: Île
    @Published var islandEnabled: Bool { didSet { defaults.set(islandEnabled, forKey: Keys.islandEnabled) } }
    @Published var expandOnHover: Bool { didSet { defaults.set(expandOnHover, forKey: Keys.expandOnHover) } }
    @Published var hoverDelay: Double { didSet { defaults.set(hoverDelay, forKey: Keys.hoverDelay) } }
    @Published var expandedWidth: Double { didSet { defaults.set(expandedWidth, forKey: Keys.expandedWidth) } }
    /// Points ajoutés sous l'encoche à la pilule (repos, compact), quand macOS annonce une encoche plus courte
    /// que la vraie. Valeur de départ propre à la machine : voir `NotchGeometry.suggestedCoverMargin`.
    @Published var notchCoverMargin: Double { didSet { defaults.set(notchCoverMargin, forKey: Keys.notchCoverMargin) } }
    @Published var haptics: Bool { didSet { defaults.set(haptics, forKey: Keys.haptics) } }

    // MARK: Widgets
    @Published var showMedia: Bool { didSet { defaults.set(showMedia, forKey: Keys.showMedia) } }
    /// Masquer la pilule de lecture quand la vidéo est déjà visible (onglet ouvert ou plein écran).
    @Published var hideVisibleVideo: Bool { didSet { defaults.set(hideVisibleVideo, forKey: Keys.hideVisibleVideo) } }
    @Published var showPrivacy: Bool { didSet { defaults.set(showPrivacy, forKey: Keys.showPrivacy) } }
    @Published var showBattery: Bool { didSet { defaults.set(showBattery, forKey: Keys.showBattery) } }
    @Published var showTimer: Bool { didSet { defaults.set(showTimer, forKey: Keys.showTimer) } }

    /// Apps dont l'activité (lecture, appel) n'est jamais affichée dans l'île.
    @Published var ignoredApps: [String] { didSet { defaults.set(ignoredApps, forKey: Keys.ignoredApps) } }

    // MARK: Calendrier, étagère, Concentration
    @Published var showCalendar: Bool { didSet { defaults.set(showCalendar, forKey: Keys.showCalendar) } }
    @Published var showShelf: Bool { didSet { defaults.set(showShelf, forKey: Keys.showShelf) } }
    @Published var showFocus: Bool { didSet { defaults.set(showFocus, forKey: Keys.showFocus) } }
    @Published var showReminders: Bool { didSet { defaults.set(showReminders, forKey: Keys.showReminders) } }
    @Published var showDownloads: Bool { didSet { defaults.set(showDownloads, forKey: Keys.showDownloads) } }
    /// Historique du presse-papiers dans le panneau étendu (désactivé par défaut : contenu potentiellement sensible).
    @Published var showClipboard: Bool { didSet { defaults.set(showClipboard, forKey: Keys.showClipboard) } }
    /// Barre de recherche (apps et fichiers) en haut du panneau étendu.
    @Published var showSearch: Bool { didSet { defaults.set(showSearch, forKey: Keys.showSearch) } }
    /// Ville de la météo (vide = météo désactivée).
    @Published var weatherCity: String { didSet { defaults.set(weatherCity, forKey: Keys.weatherCity) } }
    /// Alerte quand la batterie atteint 100 % sur secteur.
    @Published var showFullCharge: Bool { didSet { defaults.set(showFullCharge, forKey: Keys.showFullCharge) } }

    // MARK: Retours système
    /// Afficher les changements de volume / luminosité dans l'île.
    @Published var showSystemHUD: Bool { didSet { defaults.set(showSystemHUD, forKey: Keys.showSystemHUD) } }
    /// Intercepter les touches pour remplacer la bulle de macOS (Accessibilité).
    @Published var replaceSystemHUD: Bool { didSet { defaults.set(replaceSystemHUD, forKey: Keys.replaceSystemHUD) } }

    // MARK: Général
    @Published var language: AppLanguage { didSet { defaults.set(language.rawValue, forKey: Keys.language) } }
    @Published var allScreens: Bool { didSet { defaults.set(allScreens, forKey: Keys.allScreens) } }
    /// Écran sans encoche (téléviseur, moniteur) : île cachée tant que la souris ne touche pas le haut de l'écran.
    @Published var hideWithoutNotch: Bool { didSet { defaults.set(hideWithoutNotch, forKey: Keys.hideWithoutNotch) } }
    /// Recherche quotidienne des mises à jour au lancement.
    @Published var autoCheckUpdates: Bool { didSet { defaults.set(autoCheckUpdates, forKey: Keys.autoCheckUpdates) } }
    /// Raccourci clavier global pour ouvrir / fermer l'île.
    @Published var hotKey: HotKeyChoice { didSet { defaults.set(hotKey.rawValue, forKey: Keys.hotKey) } }
    /// Le raccourci choisi est déjà pris par une autre app (non enregistré).
    @Published var hotKeyFailed = false

    var hasLaunchedBefore: Bool {
        get { defaults.bool(forKey: Keys.hasLaunchedBefore) }
        set { defaults.set(newValue, forKey: Keys.hasLaunchedBefore) }
    }

    private enum Keys {
        static let notchStyle = "notchStyle"
        static let bezelRadius = "bezelRadius"
        static let glassTint = "glassTint"
        static let glassFade = "glassFade"
        static let earSize = "earSize"
        static let idleLeft = "idleLeft"
        static let idleRight = "idleRight"
        static let gradientEnabled = "gradientEnabled"
        static let gradientReach = "gradientReach"
        static let gradientSolid = "gradientSolid"
        static let gradientCurve = "gradientCurve"
        static let gradientIntensity = "gradientIntensity"
        static let gradientPlacement = "gradientPlacement"
        static let gradientReversed = "gradientReversed"
        static let islandEnabled = "islandEnabled"
        static let expandOnHover = "expandOnHover"
        static let hoverDelay = "hoverDelay"
        static let expandedWidth = "expandedWidth"
        static let notchCoverMargin = "notchCoverMargin"
        static let haptics = "haptics"
        static let showMedia = "showMedia"
        static let hideVisibleVideo = "hideVisibleVideo"
        static let showPrivacy = "showPrivacy"
        static let showBattery = "showBattery"
        static let showTimer = "showTimer"
        static let allScreens = "allScreens"
        static let hideWithoutNotch = "hideWithoutNotch"
        static let language = "language"
        static let ignoredApps = "ignoredApps"
        static let showSystemHUD = "showSystemHUD"
        static let showCalendar = "showCalendar"
        static let showShelf = "showShelf"
        static let showFocus = "showFocus"
        static let replaceSystemHUD = "replaceSystemHUD"
        static let hasLaunchedBefore = "hasLaunchedBefore"
        static let hotKey = "hotKey"
        static let autoCheckUpdates = "autoCheckUpdates"
        static let theme = "theme"
        static let showNotifications = "showNotifications"
        static let notificationApps = "notificationApps"
        static let notificationAllApps = "notificationAllApps"
        static let notificationShowContent = "notificationShowContent"
        static let notificationExpand = "notificationExpand"
        static let showThermal = "showThermal"
        static let showDiskAlert = "showDiskAlert"
        static let diskThreshold = "diskThreshold"
        static let themeIntensity = "themeIntensity"
        static let themeGlow = "themeGlow"
        static let themeCustomHex = "themeCustomHex"
        static let themeMaterial = "themeMaterial"
        static let themeTint = "themeTint"
        static let themeGlassClarity = "themeGlassClarity"
        static let themeGlassSeeThrough = "themeGlassSeeThrough"
        static let themeGlassDim = "themeGlassDim"
        static let themeFrostThickness = "themeFrostThickness"
        static let themeOutline = "themeOutline"
        static let themeFade = "themeFade"
        static let themeFadeWidth = "themeFadeWidth"
        static let themeOutlineFade = "themeOutlineFade"
        static let themeCustomHex2 = "themeCustomHex2"
        static let themeBackdrop = "themeBackdrop"
        static let themeExpandedOnly = "themeExpandedOnly"
        static let showReminders = "showReminders"
        static let showDownloads = "showDownloads"
        static let showClipboard = "showClipboard"
        static let showSearch = "showSearch"
        static let weatherCity = "weatherCity"
        static let showFullCharge = "showFullCharge"
    }

    private init() {
        defaults.register(defaults: [
            // Fond d'origine : dégradé vertical, noir en haut de l'écran, derrière les fenêtres.
            Keys.notchStyle: NotchStyle.verticalGradient.rawValue,
            Keys.bezelRadius: 12.0,
            Keys.glassTint: 0.35,
            Keys.glassFade: GlassFade.none.rawValue,
            Keys.earSize: 14.0,
            Keys.idleLeft: IdleInfo.none.rawValue,
            Keys.idleRight: IdleInfo.none.rawValue,
            Keys.gradientEnabled: true,
            Keys.gradientReach: 0.0,
            Keys.gradientSolid: 0.0,
            Keys.gradientCurve: 1.24,
            Keys.gradientIntensity: 1.0,
            Keys.gradientPlacement: GradientPlacement.behindWindows.rawValue,
            Keys.gradientReversed: false,
            Keys.islandEnabled: true,
            Keys.expandOnHover: true,
            Keys.hoverDelay: 0.15,
            Keys.expandedWidth: 440.0,
            Keys.notchCoverMargin: NotchGeometry.suggestedCoverMargin,
            Keys.haptics: true,
            Keys.showMedia: true,
            Keys.hideVisibleVideo: true,
            Keys.showPrivacy: true,
            Keys.showBattery: true,
            Keys.showTimer: true,
            Keys.allScreens: false,
            Keys.hideWithoutNotch: true,
            Keys.language: AppLanguage.system.rawValue,
            Keys.showSystemHUD: true,
            Keys.showCalendar: true,
            Keys.showShelf: true,
            Keys.showFocus: true,
            Keys.replaceSystemHUD: false,
            Keys.hotKey: HotKeyChoice.optionCommandN.rawValue,
            Keys.autoCheckUpdates: true,
            Keys.showNotifications: false,
            Keys.notificationApps: ["com.apple.MobileSMS", "com.apple.mail", "com.tinyspeck.slackmacgap"],
            Keys.notificationAllApps: false,
            Keys.notificationShowContent: true,
            Keys.notificationExpand: false,
            Keys.showThermal: true,
            Keys.showDiskAlert: true,
            Keys.diskThreshold: 0.10,
            Keys.themeIntensity: 0.6,
            Keys.themeGlassSeeThrough: 0.3,
            Keys.themeFade: 1.0,
            Keys.themeOutlineFade: 60.0,
            Keys.themeCustomHex: "#9F40F2",
            Keys.themeCustomHex2: "#22D3EE",
            Keys.themeBackdrop: true,
            Keys.themeExpandedOnly: false,
            Keys.showReminders: false,
            Keys.showDownloads: true,
            Keys.showClipboard: false,
            Keys.showSearch: true,
            Keys.weatherCity: "",
            Keys.showFullCharge: true,
        ])
        let storedStyle = defaults.string(forKey: Keys.notchStyle) ?? ""
        // Les anciens styles « Île toujours active » et « Île fondue » deviennent « Encoche fondue ».
        notchStyle = NotchStyle(rawValue: storedStyle) ?? (storedStyle.lowercased().contains("island") ? .melted : .gradient)
        bezelRadius = defaults.double(forKey: Keys.bezelRadius)
        glassTint = defaults.double(forKey: Keys.glassTint)
        glassFade = GlassFade(rawValue: defaults.string(forKey: Keys.glassFade) ?? "") ?? .none
        earSize = defaults.double(forKey: Keys.earSize)
        idleLeft = IdleInfo(rawValue: defaults.string(forKey: Keys.idleLeft) ?? "") ?? .none
        idleRight = IdleInfo(rawValue: defaults.string(forKey: Keys.idleRight) ?? "") ?? .none
        gradientEnabled = defaults.bool(forKey: Keys.gradientEnabled)
        gradientReach = defaults.double(forKey: Keys.gradientReach)
        gradientSolid = defaults.double(forKey: Keys.gradientSolid)
        gradientCurve = defaults.double(forKey: Keys.gradientCurve)
        gradientIntensity = defaults.double(forKey: Keys.gradientIntensity)
        gradientReversed = defaults.bool(forKey: Keys.gradientReversed)
        gradientPlacement = GradientPlacement(rawValue: defaults.string(forKey: Keys.gradientPlacement) ?? "") ?? .aboveWindows
        islandEnabled = defaults.bool(forKey: Keys.islandEnabled)
        expandOnHover = defaults.bool(forKey: Keys.expandOnHover)
        hoverDelay = defaults.double(forKey: Keys.hoverDelay)
        expandedWidth = defaults.double(forKey: Keys.expandedWidth)
        notchCoverMargin = defaults.double(forKey: Keys.notchCoverMargin)
        haptics = defaults.bool(forKey: Keys.haptics)
        showMedia = defaults.bool(forKey: Keys.showMedia)
        hideVisibleVideo = defaults.bool(forKey: Keys.hideVisibleVideo)
        showPrivacy = defaults.bool(forKey: Keys.showPrivacy)
        showBattery = defaults.bool(forKey: Keys.showBattery)
        showTimer = defaults.bool(forKey: Keys.showTimer)
        allScreens = defaults.bool(forKey: Keys.allScreens)
        hideWithoutNotch = defaults.bool(forKey: Keys.hideWithoutNotch)
        language = AppLanguage(rawValue: defaults.string(forKey: Keys.language) ?? "") ?? .system
        ignoredApps = defaults.stringArray(forKey: Keys.ignoredApps) ?? []
        showSystemHUD = defaults.bool(forKey: Keys.showSystemHUD)
        showCalendar = defaults.bool(forKey: Keys.showCalendar)
        showShelf = defaults.bool(forKey: Keys.showShelf)
        showFocus = defaults.bool(forKey: Keys.showFocus)
        replaceSystemHUD = defaults.bool(forKey: Keys.replaceSystemHUD)
        showReminders = defaults.bool(forKey: Keys.showReminders)
        showDownloads = defaults.bool(forKey: Keys.showDownloads)
        showClipboard = defaults.bool(forKey: Keys.showClipboard)
        showSearch = defaults.bool(forKey: Keys.showSearch)
        weatherCity = defaults.string(forKey: Keys.weatherCity) ?? ""
        showFullCharge = defaults.bool(forKey: Keys.showFullCharge)
        showNotifications = defaults.bool(forKey: Keys.showNotifications)
        notificationApps = defaults.stringArray(forKey: Keys.notificationApps) ?? []
        notificationAllApps = defaults.bool(forKey: Keys.notificationAllApps)
        notificationShowContent = defaults.bool(forKey: Keys.notificationShowContent)
        notificationExpand = defaults.bool(forKey: Keys.notificationExpand)
        showThermal = defaults.bool(forKey: Keys.showThermal)
        showDiskAlert = defaults.bool(forKey: Keys.showDiskAlert)
        diskThreshold = defaults.double(forKey: Keys.diskThreshold)
        // Thème : matière et couleur. Sans valeur enregistrée, on reprend l'ancien réglage `theme` (≤ 1.3) :
        // son intensité valait transparence pour le verre, et son liseré devient le contour lumineux.
        let legacy = ThemeStyle.migrate(legacy: defaults.string(forKey: Keys.theme) ?? "")
        let storedMaterial = defaults.string(forKey: Keys.themeMaterial).flatMap(ThemeMaterial.init(rawValue:))
        themeMaterial = storedMaterial ?? legacy.material
        themeTint = defaults.string(forKey: Keys.themeTint).flatMap(ThemeTint.init(rawValue:)) ?? legacy.tint
        themeIntensity = defaults.double(forKey: Keys.themeIntensity)
        themeGlassSeeThrough = defaults.double(forKey: Keys.themeGlassSeeThrough)
        themeFrostThickness = defaults.string(forKey: Keys.themeFrostThickness).flatMap(FrostThickness.init(rawValue:)) ?? .regular
        // Teinte sombre : sans valeur enregistrée, équivalent de l'ancien réglage unique « transparence »
        // (`themeGlassClarity`, ou l'intensité de l'ancien thème verre), sinon la valeur d'origine.
        let storedDim = defaults.object(forKey: Keys.themeGlassDim) != nil
        if storedDim {
            themeGlassDim = defaults.double(forKey: Keys.themeGlassDim)
        } else if defaults.object(forKey: Keys.themeGlassClarity) != nil {
            themeGlassDim = ThemeStyle.dim(legacyClarity: defaults.double(forKey: Keys.themeGlassClarity),
                                           material: storedMaterial ?? legacy.material)
        } else if storedMaterial == nil && legacy.material.isGlass {
            themeGlassDim = ThemeStyle.dim(legacyClarity: defaults.double(forKey: Keys.themeIntensity), material: legacy.material)
        } else {
            themeGlassDim = 0.4
        }
        if defaults.object(forKey: Keys.themeOutline) != nil {
            themeOutline = defaults.double(forKey: Keys.themeOutline)
        } else {
            themeOutline = defaults.bool(forKey: Keys.themeGlow) ? 0.6 : (legacy.material.isGlass ? 0.35 : 0)
        }
        themeFade = defaults.double(forKey: Keys.themeFade)
        // La largeur n'avait pas son propre réglage : elle suivait la hauteur.
        themeFadeWidth = defaults.object(forKey: Keys.themeFadeWidth) != nil
            ? defaults.double(forKey: Keys.themeFadeWidth) : defaults.double(forKey: Keys.themeFade)
        themeOutlineFade = defaults.double(forKey: Keys.themeOutlineFade)
        themeCustomHex = defaults.string(forKey: Keys.themeCustomHex) ?? "#9F40F2"
        themeCustomHex2 = defaults.string(forKey: Keys.themeCustomHex2) ?? "#22D3EE"
        themeBackdrop = defaults.bool(forKey: Keys.themeBackdrop)
        themeExpandedOnly = defaults.bool(forKey: Keys.themeExpandedOnly)
        autoCheckUpdates = defaults.bool(forKey: Keys.autoCheckUpdates)
        hotKey = HotKeyChoice(rawValue: defaults.string(forKey: Keys.hotKey) ?? "") ?? .optionCommandN
        if storedMaterial == nil {
            // Reprise faite une fois pour toutes : on enregistre le résultat.
            defaults.set(themeMaterial.rawValue, forKey: Keys.themeMaterial)
            defaults.set(themeTint.rawValue, forKey: Keys.themeTint)
            defaults.set(themeOutline, forKey: Keys.themeOutline)
        }
        if !storedDim { defaults.set(themeGlassDim, forKey: Keys.themeGlassDim) }
        if defaults.object(forKey: Keys.themeFadeWidth) == nil { defaults.set(themeFadeWidth, forKey: Keys.themeFadeWidth) }
    }
}
