import AppKit
import ApplicationServices
import Combine
import IOKit.pwr_mgt

/// Dit si la vidéo en cours de lecture est déjà sous les yeux de l'utilisateur : onglet ouvert au premier plan,
/// ou vidéo en plein écran. L'île n'affiche alors pas la pilule de lecture, comme sur iPhone.
///
/// Deux indices, du moins au plus exigeant en autorisations :
/// 1. l'app qui joue empêche la mise en veille de l'écran. Navigateurs et lecteurs vidéo ne le font que pendant
///    qu'une image est visible, mais Chrome garde l'assertion une dizaine de secondes après un changement d'onglet ;
/// 2. le titre de sa fenêtre active (Accessibilité, seulement si déjà accordée) : il contient celui de la lecture
///    sur la page de la vidéo, même après défilement, et change aussitôt qu'on change d'onglet.
final class MediaVisibilityMonitor: NSObject, ObservableObject {
    static let shared = MediaVisibilityMonitor()

    @Published private(set) var isOnScreen = false

    enum Page: Equatable { case unknown, namedAfterMedia, titled(String) }

    private struct Playback: Equatable { let bundleID: String; let title: String }

    private var playback: Playback?
    private var timer: Timer?
    private var misses = 0
    /// Titre de la fenêtre où la vidéo a été vue, pour les sites dont la page ne porte pas le titre de la vidéo.
    private var page = Page.unknown
    private var checking = false
    private var cancellables = Set<AnyCancellable>()
    private let queue = DispatchQueue(label: "com.notchisland.media-visibility", qos: .userInitiated)

    /// Vérifications négatives de suite avant de réafficher la pilule : évite un clignotement quand une vidéo
    /// s'enchaîne et que la page met un instant à changer de titre.
    private static let missesBeforeShowing = 2
    /// Apps de musique : leur lecture reste dans l'île même quand leur fenêtre est devant.
    private static let musicApps: Set<String> = [MediaMonitor.musicID, MediaMonitor.spotifyID]

    func start(media: MediaMonitor) {
        guard cancellables.isEmpty else { return }
        // Pas de `receive(on:)` : la réponse doit être prête avant que la vue ne se redessine.
        Publishers.CombineLatest3(media.$track, media.$isPlaying, AppSettings.shared.$hideVisibleVideo)
            .map { track, playing, enabled -> Playback? in
                guard enabled, playing, let track, let bundleID = track.bundleID, !bundleID.isEmpty,
                      !Self.musicApps.contains(bundleID) else { return nil }
                return Playback(bundleID: bundleID, title: track.title)
            }
            .removeDuplicates()
            .sink { [weak self] in self?.update($0) }
            .store(in: &cancellables)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(check), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(check), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
    }

    private func update(_ new: Playback?) {
        let previous = playback
        playback = new
        guard let new else {
            timer?.invalidate()
            timer = nil
            set(false)
            return
        }
        // Lecture lancée depuis l'app au premier plan : on la suppose visible le temps de vérifier.
        if previous == nil, Self.isFrontmost(new.bundleID) { set(true) }
        misses = 0
        page = .unknown
        if timer == nil {
            let t = Timer(timeInterval: 0.5, target: self, selector: #selector(check), userInfo: nil, repeats: true)
            t.tolerance = 0.1
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
        check()
    }

    @objc private func check() {
        guard let playback, !checking else { return }
        checking = true
        let front = NSWorkspace.shared.frontmostApplication
        let frontPID = Self.belongs(front?.bundleIdentifier, to: playback.bundleID) ? front?.processIdentifier : nil
        let pids = Set(NSRunningApplication.runningApplications(withBundleIdentifier: playback.bundleID)
            .map(\.processIdentifier))
        let page = page
        // Hors du thread principal : l'Accessibilité attend la réponse de l'autre app.
        queue.async { [weak self] in
            let (visible, newPage) = Self.look(title: playback.title, page: page, frontPID: frontPID, pids: pids)
            DispatchQueue.main.async {
                guard let self else { return }
                self.checking = false
                guard self.playback == playback else { return }
                self.page = newPage
                if visible {
                    self.misses = 0
                    self.set(true)
                } else {
                    self.misses += 1
                    if self.misses >= Self.missesBeforeShowing { self.set(false) }
                }
            }
        }
    }

    private func set(_ value: Bool) {
        if isOnScreen != value { isOnScreen = value }
    }

    // MARK: Indices

    private static func look(title: String, page: Page, frontPID: pid_t?, pids: Set<pid_t>) -> (Bool, Page) {
        if let frontPID {
            return decide(awake: keepsDisplayAwake(pids.union([frontPID])),
                          windowTitle: focusedWindowTitle(of: frontPID), mediaTitle: title, page: page)
        }
        // L'app n'a pas le focus : visible seulement si elle remplit un écran (vidéo en plein écran à côté).
        return (keepsDisplayAwake(pids) && fillsAScreen(pids), page)
    }

    /// Décision pour l'app au premier plan, et ce qu'on a appris du titre de la page.
    static func decide(awake: Bool, windowTitle: String?, mediaTitle: String, page: Page) -> (Bool, Page) {
        // Titre illisible (pas d'Accessibilité) ou vide (fenêtre plein écran de certains lecteurs).
        guard let windowTitle, !windowTitle.isEmpty else { return (awake, page) }
        if matches(windowTitle: windowTitle, mediaTitle: mediaTitle) { return (true, .namedAfterMedia) }
        switch page {
        case .namedAfterMedia: return (false, page)          // autre onglet
        case .titled(let known): return (awake && windowTitle == known, page)
        case .unknown: return awake ? (true, .titled(windowTitle)) : (false, page)
        }
    }

    private static func isFrontmost(_ bundleID: String) -> Bool {
        belongs(NSWorkspace.shared.frontmostApplication?.bundleIdentifier, to: bundleID)
    }

    /// Les apps web installées par Chrome ont leur propre identifiant (« com.google.Chrome.app.… »).
    static func belongs(_ candidate: String?, to bundleID: String) -> Bool {
        guard let candidate else { return false }
        return candidate == bundleID || candidate.hasPrefix(bundleID + ".app.")
    }

    private static func keepsDisplayAwake(_ pids: Set<pid_t>) -> Bool {
        var result: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&result) == kIOReturnSuccess,
              let byProcess = result?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return false }
        return byProcess.contains { pid, assertions in
            assertions.contains { assertion in
                let owner = (assertion["AssertionOnBehalfOfPID"] as? NSNumber)?.int32Value ?? pid.int32Value
                return (pids.contains(pid.int32Value) || pids.contains(owner)) && isDisplayAssertion(assertion)
            }
        }
    }

    static func isDisplayAssertion(_ assertion: [String: Any]) -> Bool {
        let type = assertion[kIOPMAssertionTypeKey] as? String
        let level = (assertion[kIOPMAssertionLevelKey] as? NSNumber)?.intValue ?? 0
        return level != 0 && (type == kIOPMAssertionTypePreventUserIdleDisplaySleep as String
                              || type == kIOPMAssertionTypeNoDisplaySleep as String)
    }

    private static func focusedWindowTitle(of pid: pid_t) -> String? {
        guard AXIsProcessTrusted() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.3)
        var window: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &window) == .success,
              let window, CFGetTypeID(window) == AXUIElementGetTypeID() else { return nil }
        var title: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window as! AXUIElement, kAXTitleAttribute as CFString, &title) == .success
        else { return nil }
        return title as? String
    }

    /// La fenêtre la plus en avant d'un des écrans appartient à l'app et le remplit (à l'encoche près).
    private static func fillsAScreen(_ pids: Set<pid_t>) -> Bool {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return false }
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(16, &displays, &count) == .success else { return false }
        return displays.prefix(Int(count)).map(CGDisplayBounds).contains { screen in
            for window in windows where window[kCGWindowLayer as String] as? Int == 0 {
                guard let dictionary = window[kCGWindowBounds as String] as? NSDictionary,
                      let bounds = CGRect(dictionaryRepresentation: dictionary),
                      bounds.intersects(screen) else { continue }
                let pid = (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value ?? 0
                return pids.contains(pid) && fills(bounds, screen: screen)
            }
            return false
        }
    }

    static func fills(_ window: CGRect, screen: CGRect) -> Bool {
        window.width >= screen.width && window.maxY >= screen.maxY && window.minY <= screen.minY + 45
    }

    /// Le titre de la fenêtre (« (3) Titre - YouTube - Google Chrome ») contient celui de la lecture, en mots entiers.
    static func matches(windowTitle: String, mediaTitle: String) -> Bool {
        let window = normalized(windowTitle)
        let media = normalized(mediaTitle)
        return !media.isEmpty && " \(window) ".contains(" \(media) ")
    }

    private static func normalized(_ text: String) -> String {
        // Compteur de notifications ajouté par certains sites : « (3) Titre ».
        let text = text.replacingOccurrences(of: #"^\s*\(\d+\+?\)\s*"#, with: "", options: .regularExpression)
        return text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
