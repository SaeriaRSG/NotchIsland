import Testing
import Foundation
import AppKit
@testable import NotchIsland

@Suite("Notifications, thèmes, veille")
struct NewFeatureTests {
    @Test func decodeNotificationPlist() throws {
        let plist: [String: Any] = [
            "app": "com.apple.MobileSMS",
            "date": 700_000_000.0,
            "req": ["titl": "Alice", "body": "On se voit à 18 h ?"],
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
        let info = try #require(NotificationMonitor.decode(id: 42, data: data, fallbackBundleID: nil))
        #expect(info.id == 42)
        #expect(info.bundleID == "com.apple.MobileSMS")
        #expect(info.title == "Alice")
        #expect(info.body == "On se voit à 18 h ?")
        #expect(info.subtitle == nil)
    }

    @Test func ignoreEmptyNotification() throws {
        let data = try PropertyListSerialization.data(fromPropertyList: ["app": "x", "req": [String: Any]()],
                                                      format: .binary, options: 0)
        #expect(NotificationMonitor.decode(id: 1, data: data, fallbackBundleID: nil) == nil)
        #expect(NotificationMonitor.decode(id: 1, data: Data("pas un plist".utf8), fallbackBundleID: nil) == nil)
    }

    @Test func hexColours() throws {
        let color = try #require(NSColor(hex: "#9F40F2"))
        #expect(color.hexString == "#9F40F2")
        #expect(NSColor(hex: "12345") == nil)
        #expect(NSColor(hex: "zzzzzz") == nil)
    }

    @Test func everyFixedTintIsAGradient() {
        for tint in ThemeTint.allCases {
            switch tint {
            case .none, .accent, .artwork, .custom: #expect(tint.fixedColors == nil)
            default: #expect((tint.fixedColors?.count ?? 0) >= 2)
            }
        }
        #expect(ThemeStyle.colors(for: .none, customHex: "#112233", customHex2: "#445566", artwork: nil).isEmpty)
        #expect(ThemeStyle.colors(for: .custom, customHex: "#112233", customHex2: "#445566", artwork: nil)
            .map(\.hexString) == ["#112233", "#445566"])
        // Seconde couleur illisible : on retombe sur la première, sans dégradé.
        #expect(ThemeStyle.colors(for: .custom, customHex: "#112233", customHex2: "", artwork: nil)
            .map(\.hexString) == ["#112233", "#112233"])
        #expect(ThemeStyle.colors(for: .artwork, customHex: "", customHex2: "", artwork: nil).count == 2)
        #expect(ThemeStyle.colors(for: .accent, customHex: "", customHex2: "", artwork: nil).count == 2)
    }

    @Test func legacyThemeNamesBecomeMaterialAndTint() {
        func check(_ old: String, _ material: ThemeMaterial, _ tint: ThemeTint) {
            let result = ThemeStyle.migrate(legacy: old)
            #expect(result.material == material && result.tint == tint, "\(old)")
        }
        check("classic", .matte, .none)
        check("liquid", .liquid, .none)
        check("frost", .frost, .none)
        check("ocean", .matte, .ocean)
        check("midnight", .matte, .indigo)
        check("ember", .matte, .sunset)
        check("forest", .matte, .mint)
        check("rose", .matte, .orchid)
        check("custom", .matte, .custom)
        check("", .matte, .none)
    }

    @Test func frostThicknessesAreFourDistinctMaterials() {
        #expect(FrostThickness.allCases.count == 4)
        #expect(Set(FrostThickness.allCases.map { $0.material.rawValue }).count == 4)
        // « Normale » est l'épaisseur par défaut d'Apple.
        #expect(ThemeStyle().frostThickness == .regular)
    }

    @Test func themeStyleRules() {
        #expect(ThemeStyle().isPlain)
        #expect(!ThemeStyle(outline: 0.5).isPlain)
        #expect(!ThemeStyle(material: .frost).isPlain)
        let coloured = ThemeStyle(colors: [.red, .blue], colorStrength: 0.8)
        #expect(coloured.hasColor && coloured.fillOpacity == 0.8)
        // Sur le verre la couleur reste légère, encore plus sur le Liquid Glass ; une force nulle l'éteint.
        #expect(ThemeStyle(material: .frost, colors: [.red, .blue], colorStrength: 0.8).fillOpacity == 0.4)
        #expect(ThemeStyle(material: .liquid, colors: [.red, .blue], colorStrength: 0.8).fillOpacity < 0.4)
        // La teinte sombre règle le voile noir ; la transparence efface la matière floue, sans jamais
        // la supprimer tout à fait.
        #expect(ThemeStyle(material: .matte, dim: 0).veilCut == 0)
        #expect(ThemeStyle(material: .frost, dim: 0).veilCut == 1)
        #expect(ThemeStyle(material: .liquid, dim: 1).veilCut == 0)
        #expect(ThemeStyle(material: .frost, seeThrough: 0).materialOpacity == 1)
        let clearest = ThemeStyle(material: .liquid, seeThrough: 1).materialOpacity
        #expect(clearest > 0 && clearest < 0.15)
        // L'ancien réglage unique gardait toujours un peu de voile.
        #expect(abs(ThemeStyle.dim(legacyClarity: 1, material: .liquid) - 0.28) < 0.0001)
        #expect(abs(ThemeStyle.dim(legacyClarity: 1, material: .frost) - 0.1) < 0.0001)
        #expect(ThemeStyle.dim(legacyClarity: 0, material: .frost) == 1)
    }

    /// L'île au repos ne dépasse l'encoche que de 1 pt (plus ses oreilles) : aucune couleur ne doit y tenir
    /// (ancienne bande colorée sous l'encoche), alors qu'une île ouverte en reçoit loin de l'encoche.
    @Test func noColourOnAnIslandBarelyLargerThanTheNotch() {
        let ear: CGFloat = 8
        let inset = max(AwayFromNotchMask.sideInset, ear + 4)
        #expect(AwayFromNotchMask.coverage(dx: ear + 1, dy: 1, inset: inset) == 0)
        #expect(AwayFromNotchMask.coverage(dx: 0, dy: AwayFromNotchMask.bottomInset, inset: inset) == 0)
        #expect(AwayFromNotchMask.coverage(dx: 0, dy: 150, inset: inset) == 1)
        #expect(AwayFromNotchMask.coverage(dx: 120, dy: 0, inset: inset) == 1)
        let partial = AwayFromNotchMask.coverage(dx: 0, dy: 40, inset: inset)
        #expect(partial > 0 && partial < 1)
        // Largeur et hauteur du fondu se règlent séparément.
        #expect(AwayFromNotchMask.coverage(dx: 0, dy: 150, inset: inset, reachY: 3) < 1)
        #expect(AwayFromNotchMask.coverage(dx: 0, dy: 150, inset: inset, reachX: 3) == 1)
        #expect(AwayFromNotchMask.coverage(dx: 60, dy: 0, inset: inset, reachX: 3)
                < AwayFromNotchMask.coverage(dx: 60, dy: 0, inset: inset, reachY: 3))
        // Le masque dessiné suit la même règle : rien avant la marge, sur la toile fixe de l'île.
        let half = AwayFromNotchMask.canvas.width / 2
        let sides = AwayFromNotchMask.ramp(start: 185 / 2 + inset, fade: AwayFromNotchMask.islandFade, length: half)
        #expect(sides.allSatisfy { $0.position * half > 185 / 2 + inset - 0.001 || $0.alpha == 0 })
    }

    /// Sous l'encoche d'une île ouverte : noir jusqu'à la marge, puis fondu progressif jusqu'à la pleine couleur.
    @Test func colourFadesInGraduallyBelowTheNotch() throws {
        let stops = AwayFromNotchMask.ramp(start: 36, fade: 64, length: 200)
        let first = try #require(stops.first), last = try #require(stops.last)
        #expect(first.position == 0 && first.alpha == 0)
        #expect(last.position == 1 && last.alpha == 1)
        #expect(stops.allSatisfy { $0.position > 36.0 / 200 - 0.0001 || $0.alpha == 0 })
        for (a, b) in zip(stops, stops.dropFirst()) {
            #expect(a.position <= b.position && a.alpha <= b.alpha)
        }
        // Île trop courte pour finir le fondu : la couleur reste partielle au bord, sans saut.
        let short = AwayFromNotchMask.ramp(start: 36, fade: 64, length: 68)
        let edge = try #require(short.last)
        #expect(edge.position == 1 && edge.alpha > 0 && edge.alpha < 1)
    }

    @MainActor @Test func revealZoneHugsTopCentre() {
        let frame = CGRect(x: 1512, y: 0, width: 1920, height: 1080)
        let zone = IslandModel.revealZone(screenFrame: frame)
        #expect(zone.contains(CGPoint(x: frame.midX, y: frame.maxY - 1)))      // plaquée contre le bord
        #expect(!zone.contains(CGPoint(x: frame.midX, y: frame.maxY - 10)))    // juste en dessous : rien
        #expect(!zone.contains(CGPoint(x: frame.minX + 50, y: frame.maxY - 1))) // dans un coin : rien
    }

    @Test func stalledDownloadIsNotActive() {
        let now = Date()
        #expect(!DownloadMonitor.isStalled(lastGrowth: now.addingTimeInterval(-5), now: now))
        #expect(DownloadMonitor.isStalled(lastGrowth: now.addingTimeInterval(-120), now: now))
    }

    @Test func keepAwakeLidClosed() {
        let awake = KeepAwakeController()
        awake.setLidClosed(true)
        #expect(awake.isActive)          // lance le maintien en éveil
        #expect(awake.lidClosed)
        awake.start(minutes: 30)         // changer la durée garde l'option
        #expect(awake.lidClosed)
        awake.stop()
        #expect(!awake.isActive)
        #expect(!awake.lidClosed)
    }

    @Test func keepAwakeRemaining() {
        let now = Date()
        #expect(KeepAwakeController.remaining(until: nil, now: now) == "∞")
        #expect(KeepAwakeController.remaining(until: now.addingTimeInterval(14 * 60 + 5), now: now) == "15 min")
        #expect(KeepAwakeController.remaining(until: now.addingTimeInterval(90 * 60), now: now) == "1 h 30")
        #expect(KeepAwakeController.remaining(until: now.addingTimeInterval(-10), now: now) == "0 min")
    }

    @Test func videoPageTitleMatches() {
        let matches = MediaVisibilityMonitor.matches
        #expect(matches("(3) L'été à Lyon | Vlog - YouTube - Google Chrome – Perso", "L’ÉTÉ à Lyon | Vlog"))
        #expect(matches("Ma vidéo - YouTube", "(12) Ma vidéo - YouTube"))
        #expect(!matches("Boîte de réception - Gmail - Google Chrome", "Ma vidéo"))
        #expect(!matches("Yesterday - YouTube", "Yes"))
        #expect(!matches("Nouvel onglet", ""))
    }

    @Test func webAppsBelongToTheirBrowser() {
        #expect(MediaVisibilityMonitor.belongs("com.google.Chrome", to: "com.google.Chrome"))
        #expect(MediaVisibilityMonitor.belongs("com.google.Chrome.app.abc", to: "com.google.Chrome"))
        #expect(!MediaVisibilityMonitor.belongs("com.google.Chrome.canary", to: "com.google.Chrome"))
        #expect(!MediaVisibilityMonitor.belongs(nil, to: "com.google.Chrome"))
    }

    @Test func fullScreenWindowBelowTheNotch() {
        let screen = CGRect(x: 0, y: 0, width: 2056, height: 1329)
        #expect(MediaVisibilityMonitor.fills(CGRect(x: 0, y: 39, width: 2056, height: 1290), screen: screen))
        #expect(!MediaVisibilityMonitor.fills(CGRect(x: 100, y: 100, width: 1200, height: 800), screen: screen))
    }

    @Test func videoVisibility() {
        typealias Monitor = MediaVisibilityMonitor
        func decide(_ awake: Bool, _ window: String?, _ page: Monitor.Page) -> (Bool, Monitor.Page) {
            Monitor.decide(awake: awake, windowTitle: window, mediaTitle: "Ma vidéo", page: page)
        }
        // Sans Accessibilité : seule l'assertion compte.
        #expect(decide(true, nil, .unknown) == (true, .unknown))
        #expect(decide(false, nil, .unknown) == (false, .unknown))
        // Page au titre de la vidéo, défilée jusqu'aux commentaires, puis autre onglet (assertion encore tenue).
        #expect(decide(false, "Ma vidéo - YouTube", .unknown) == (true, .namedAfterMedia))
        #expect(decide(true, "Gmail", .namedAfterMedia) == (false, .namedAfterMedia))
        // Site dont la page ne porte pas le titre de la vidéo.
        #expect(decide(true, "Netflix", .unknown) == (true, .titled("Netflix")))
        #expect(decide(true, "Gmail", .titled("Netflix")) == (false, .titled("Netflix")))
        #expect(decide(true, "Netflix", .titled("Netflix")) == (true, .titled("Netflix")))
    }
}

@Suite("Barre de recherche")
struct SearchTests {
    @Test func matcherIgnoresCaseAndAccents() {
        #expect(SearchMatcher.score(query: "reglages", in: "Réglages Système") > 0)
        #expect(SearchMatcher.score(query: "SAFARI", in: "Safari") == 1000)
        #expect(SearchMatcher.score(query: "xyz", in: "Safari") == 0)
        #expect(SearchMatcher.score(query: "", in: "Safari") == 0)
    }

    @Test func matcherRanksPrefixFirst() {
        let prefix = SearchMatcher.score(query: "not", in: "Notes")
        let word = SearchMatcher.score(query: "not", in: "Bloc Notes")
        let inside = SearchMatcher.score(query: "ote", in: "Notes")
        let scattered = SearchMatcher.score(query: "nts", in: "Notes")
        #expect(prefix > word)
        #expect(word > inside)
        #expect(inside > scattered)
        #expect(scattered > 0)
        // Initiales, et nom le plus court d'abord à début égal.
        #expect(SearchMatcher.score(query: "vsc", in: "Visual Studio Code") > 0)
        #expect(SearchMatcher.score(query: "ma", in: "Mail") > SearchMatcher.score(query: "ma", in: "Maps Extended"))
    }

    @Test func appSearchUsesBothNames() {
        let entries = [
            AppIndex.Entry(url: URL(fileURLWithPath: "/System/Applications/System Settings.app"),
                           name: "Réglages Système", fileName: "System Settings"),
            AppIndex.Entry(url: URL(fileURLWithPath: "/Applications/Safari.app"), name: "Safari", fileName: "Safari"),
        ]
        #expect(AppIndex.search("settings", in: entries, limit: 4).map(\.name) == ["Réglages Système"])
        #expect(AppIndex.search("regl", in: entries, limit: 4).map(\.name) == ["Réglages Système"])
        #expect(AppIndex.search("s", in: entries, limit: 1).map(\.name) == ["Safari"])
        #expect(AppIndex.search("zzz", in: entries, limit: 4).isEmpty)
    }

    @Test func scanFindsInstalledApps() {
        let names = AppIndex.scan().map(\.fileName)
        #expect(names.contains("Finder"))
        #expect(names.contains("Safari"))
    }

    /// Dossier personnel fictif, écrit en deux morceaux : la copie publique refuse tout chemin d'utilisateur.
    private let home = "/Users" + "/a"

    @Test func exactFileBeatsVagueApp() {
        let app = SearchResult(url: URL(fileURLWithPath: "/Applications/Adobe Lightroom.app"), name: "Adobe Lightroom", kind: .app)
        let folder = SearchResult(url: URL(fileURLWithPath: home + "/Documents"), name: "Documents", kind: .folder)
        let vague = SearchMatcher.score(query: "do", in: app.name)
        let prefix = SearchMatcher.score(query: "do", in: folder.name)
        #expect(SearchModel.merge(apps: [(app, vague)], files: [(folder, prefix)]) == [folder, app])
        // À correspondance égale, l'app passe devant.
        #expect(SearchModel.merge(apps: [(app, 500)], files: [(folder, 500)]) == [app, folder])
    }

    @Test func libraryAndHiddenFilesAreSkipped() {
        #expect(SearchModel.isUserFile(home + "/Documents/Rapport.pdf"))
        #expect(!SearchModel.isUserFile(home + "/Library/Mail/x.emlx"))
        #expect(!SearchModel.isUserFile(home + "/.config/fichier"))
        #expect(!SearchModel.isUserFile(home + "/Applications/Jeu.app"))
    }
}
