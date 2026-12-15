import AppKit

/// Déverrouillage de la session, mode Concentration et enregistrement d'écran natif.
final class SystemStatusMonitor: NSObject, ObservableObject {
    @Published private(set) var unlockEvent: Date?
    /// Mode Concentration actif (nil = aucun).
    @Published private(set) var focusModeID: String?
    @Published private(set) var focusEvent: Date?
    /// Nom du dernier mode affiché (pour l'alerte « désactivé »).
    @Published private(set) var lastFocusModeID: String?
    /// Le fichier d'état de Concentration est lisible (nécessite l'Accès complet au disque).
    @Published private(set) var focusReadable = true
    /// Début de l'enregistrement d'écran en cours (outil macOS ⇧⌘5 ou QuickTime).
    @Published private(set) var recordingSince: Date?

    private var timer: Timer?
    private var focusInitialized = false

    func start() {
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(screenUnlocked),
                                                            name: Notification.Name("com.apple.screenIsUnlocked"),
                                                            object: nil)
        poll()
        let t = Timer(timeInterval: 2, target: self, selector: #selector(poll), userInfo: nil, repeats: true)
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    @objc private func screenUnlocked() {
        unlockEvent = Date()
    }

    @objc private func poll() {
        if AppSettings.shared.showFocus { pollFocus() }
        pollRecording()
    }

    // MARK: Concentration

    private func pollFocus() {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/DoNotDisturb/DB/Assertions.json")
        guard let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            if focusReadable { focusReadable = false }
            return
        }
        if !focusReadable { focusReadable = true }

        var mode: String?
        if let entries = json["data"] as? [[String: Any]] {
            for entry in entries {
                guard let records = entry["storeAssertionRecords"] as? [[String: Any]] else { continue }
                for record in records {
                    let details = record["assertionDetails"] as? [String: Any]
                    mode = details?["assertionDetailsModeIdentifier"] as? String ?? "com.apple.donotdisturb.mode.default"
                    break
                }
                if mode != nil { break }
            }
        }

        guard mode != focusModeID || !focusInitialized else { return }
        let changed = focusInitialized
        focusInitialized = true
        if let mode { lastFocusModeID = mode }
        focusModeID = mode
        if changed { focusEvent = Date() }
    }

    static func focusName(_ id: String?) -> String {
        guard let id else { return L("Concentration", "Focus") }
        let key = id.lowercased()
        if key.contains("sleep") { return L("Sommeil", "Sleep") }
        if key.contains("work") { return L("Travail", "Work") }
        if key.contains("personal") { return L("Personnel", "Personal") }
        if key.contains("driving") { return L("Conduite", "Driving") }
        if key.contains("gaming") { return L("Jeux", "Gaming") }
        if key.contains("fitness") { return L("Forme", "Fitness") }
        if key.contains("mindfulness") { return L("Pleine conscience", "Mindfulness") }
        if key.contains("reading") { return L("Lecture", "Reading") }
        if key.contains("default") { return L("Ne pas déranger", "Do Not Disturb") }
        return L("Concentration", "Focus")
    }

    static func focusSymbol(_ id: String?) -> String {
        let key = (id ?? "").lowercased()
        if key.contains("sleep") { return "bed.double.fill" }
        if key.contains("work") { return "briefcase.fill" }
        if key.contains("personal") { return "person.fill" }
        if key.contains("driving") { return "car.fill" }
        if key.contains("gaming") { return "gamecontroller.fill" }
        if key.contains("fitness") { return "figure.run" }
        if key.contains("mindfulness") { return "brain.head.profile" }
        if key.contains("reading") { return "book.fill" }
        return "moon.fill"
    }

    // MARK: Enregistrement d'écran

    /// L'outil d'enregistrement de macOS place un bouton « arrêter » dans la barre de menus
    /// (fenêtre de `screencaptureui` au niveau des items de barre d'état) tant qu'il enregistre.
    private func pollRecording() {
        // Le nom du propriétaire est traduit (« Capture d'écran » en français) : on identifie
        // l'outil par son identifiant d'app, pas par son nom.
        let capturePIDs = Set(NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.screencaptureui")
            .map(\.processIdentifier))
        guard !capturePIDs.isEmpty else {
            if recordingSince != nil { recordingSince = nil }
            return
        }
        let statusLevel = Int(CGWindowLevelForKey(.statusWindow))
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        let recording = windows.contains { window in
            guard let pid = window[kCGWindowOwnerPID as String] as? Int32, capturePIDs.contains(pid) else { return false }
            return (window[kCGWindowLayer as String] as? Int) == statusLevel
        }
        if recording && recordingSince == nil { recordingSince = Date() }
        if !recording && recordingSince != nil { recordingSince = nil }
    }
}
