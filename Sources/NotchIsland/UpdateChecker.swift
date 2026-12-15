import AppKit
import Combine
import Security

/// Version de l'app, recherche et installation des mises à jour.
///
/// L'adresse consultée vient de la clé `NIUpdateFeedURL` de Info.plist. Deux formats sont acceptés :
///  - la dernière version d'un dépôt GitHub : `https://api.github.com/repos/<compte>/<dépôt>/releases/latest`
///    (champs `tag_name`, `html_url`, `body`, et le premier fichier `.dmg` / `.zip` de `assets`) ;
///  - un simple fichier JSON hébergé n'importe où (créé par `release.sh`) :
///    `{"version": "1.2.0", "download": "https://…/NotchIsland.dmg", "url": "https://…", "notes": "…"}`.
///
/// Installation : l'image disque est téléchargée, montée, et l'app qu'elle contient n'est installée que si
/// elle est signée par **le même certificat** que l'app en cours. Un petit script attend la fermeture de
/// l'app, remplace le paquet dans /Applications et relance la nouvelle version.
@MainActor
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()

    enum Status: Equatable {
        case idle
        case checking
        case upToDate
        case available(version: String, url: URL, notes: String?)
        case downloading(Double)
        case installing
        case failed(String)
    }

    @Published private(set) var status: Status = .idle
    @Published private(set) var lastCheck: Date?
    /// Dernière version trouvée, plus récente que celle en cours.
    @Published private(set) var release: Release?

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }

    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }

    static var feedURL: URL? {
        // Pour tester sans rien publier : open "Notch Island.app" --args -NIUpdateFeedURLOverride file:///…/latest.json
        if let override = UserDefaults.standard.string(forKey: "NIUpdateFeedURLOverride"), let url = URL(string: override) {
            return url
        }
        guard let text = Bundle.main.object(forInfoDictionaryKey: "NIUpdateFeedURL") as? String,
              !text.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return URL(string: text)
    }

    var isConfigured: Bool { Self.feedURL != nil }
    /// La version trouvée peut être installée automatiquement (fichier .dmg / .zip fourni).
    var canInstall: Bool { release?.downloadURL != nil }

    private let lastCheckKey = "lastUpdateCheck"
    private var downloadObservation: NSKeyValueObservation?

    private init() {
        lastCheck = UserDefaults.standard.object(forKey: lastCheckKey) as? Date
    }

    /// Recherche automatique au lancement, au plus une fois par jour.
    func checkIfDue() {
        guard isConfigured, AppSettings.shared.autoCheckUpdates else { return }
        if let lastCheck, Date().timeIntervalSince(lastCheck) < 86_400 { return }
        check()
    }

    func check() {
        guard let url = Self.feedURL, !isBusy else { return }
        status = .checking
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("NotchIsland/\(Self.currentVersion)", forHTTPHeaderField: "User-Agent")
        Task {
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse, http.statusCode == 404 {
                    throw UpdateError.noRelease
                }
                apply(try Self.parse(data))
            } catch {
                status = .failed(error.localizedDescription)
            }
        }
    }

    private var isBusy: Bool {
        switch status {
        case .checking, .downloading, .installing: return true
        default: return false
        }
    }

    private func apply(_ found: Release) {
        lastCheck = Date()
        UserDefaults.standard.set(lastCheck, forKey: lastCheckKey)
        if Self.isNewer(found.version, than: Self.currentVersion) {
            release = found
            status = .available(version: found.version, url: found.downloadURL ?? found.pageURL, notes: found.notes)
        } else {
            release = nil
            status = .upToDate
        }
    }

    /// Ouvre la page de la version (quand l'installation automatique n'est pas possible).
    func openReleasePage() {
        if let release { NSWorkspace.shared.open(release.pageURL) }
    }

    // MARK: Installation

    enum UpdateError: LocalizedError {
        case invalid, noRelease, noDownload, mountFailed, noApp, badSignature(String), copyFailed

        var errorDescription: String? {
            switch self {
            case .invalid: return L("Réponse illisible du serveur de mises à jour.", "Unreadable answer from the update server.")
            case .noRelease: return L("Aucune version publiée pour l'instant.", "No version published yet.")
            case .noDownload: return L("Cette version ne fournit pas de fichier à installer.", "This version has no file to install.")
            case .mountFailed: return L("Impossible d'ouvrir l'image disque téléchargée.", "Couldn't open the downloaded disk image.")
            case .noApp: return L("Aucune app Notch Island dans le fichier téléchargé.", "No Notch Island app in the downloaded file.")
            case .badSignature(let detail):
                return L("Mise à jour refusée : elle n'est pas signée par le même certificat que l'app installée (\(detail)).",
                         "Update refused: it isn't signed with the same certificate as the installed app (\(detail)).")
            case .copyFailed: return L("Impossible de préparer la nouvelle version.", "Couldn't prepare the new version.")
            }
        }
    }

    func install() {
        guard let release, let download = release.downloadURL, !isBusy else {
            if release != nil { status = .failed(UpdateError.noDownload.localizedDescription) }
            return
        }
        status = .downloading(0)
        let task = URLSession.shared.downloadTask(with: download) { [weak self] location, _, error in
            // Le fichier temporaire disparaît à la fin de ce bloc : on le déplace tout de suite.
            var saved: URL?
            if let location {
                let target = FileManager.default.temporaryDirectory
                    .appendingPathComponent("NotchIslandUpdate-\(UUID().uuidString)")
                    .appendingPathExtension(download.pathExtension.isEmpty ? "dmg" : download.pathExtension)
                if (try? FileManager.default.moveItem(at: location, to: target)) != nil { saved = target }
            }
            Task { @MainActor in
                guard let self else { return }
                self.downloadObservation = nil
                guard let saved, error == nil else {
                    self.status = .failed(error?.localizedDescription ?? UpdateError.copyFailed.localizedDescription)
                    return
                }
                self.status = .installing
                do {
                    try await Self.installDownloaded(saved)
                } catch {
                    self.status = .failed(error.localizedDescription)
                }
            }
        }
        downloadObservation = task.progress.observe(\.fractionCompleted) { [weak self] progress, _ in
            let value = progress.fractionCompleted
            Task { @MainActor in
                if case .downloading = self?.status { self?.status = .downloading(value) }
            }
        }
        task.resume()
    }

    /// Monte / décompresse le fichier, vérifie la signature, puis remplace l'app et relance.
    private static func installDownloaded(_ file: URL) async throws {
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("NotchIslandUpdate-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)

        var mountPoint: URL?
        let sourceRoot: URL
        if file.pathExtension.lowercased() == "zip" {
            try await run("/usr/bin/ditto", ["-x", "-k", file.path, work.path])
            sourceRoot = work
        } else {
            let mount = work.appendingPathComponent("mnt")
            try FileManager.default.createDirectory(at: mount, withIntermediateDirectories: true)
            do {
                try await run("/usr/bin/hdiutil", ["attach", file.path, "-nobrowse", "-readonly", "-noautoopen",
                                                    "-mountpoint", mount.path])
            } catch { throw UpdateError.mountFailed }
            mountPoint = mount
            sourceRoot = mount
        }
        // L'image disque est toujours démontée, que l'installation réussisse ou soit refusée.
        let staged: URL
        do {
            let items = (try? FileManager.default.contentsOfDirectory(at: sourceRoot, includingPropertiesForKeys: nil)) ?? []
            guard let newApp = items.first(where: { $0.pathExtension == "app" && Bundle(url: $0)?.bundleIdentifier == Bundle.main.bundleIdentifier })
            else { throw UpdateError.noApp }

            try verifySignature(of: newApp)

            // Copie hors de l'image disque avant de la démonter.
            staged = work.appendingPathComponent("Notch Island.app")
            try await run("/usr/bin/ditto", [newApp.path, staged.path])
            try verifySignature(of: staged)
        } catch {
            if let mountPoint { _ = try? await run("/usr/bin/hdiutil", ["detach", mountPoint.path, "-force"]) }
            throw error
        }
        if let mountPoint { _ = try? await run("/usr/bin/hdiutil", ["detach", mountPoint.path, "-force"]) }

        // Script détaché : attend la fin de ce processus, remplace l'app, la relance.
        let destination = Bundle.main.bundleURL
        let script = """
            while kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do sleep 0.2; done
            rm -rf \(shellQuote(destination.path))
            ditto \(shellQuote(staged.path)) \(shellQuote(destination.path))
            xattr -dr com.apple.quarantine \(shellQuote(destination.path)) 2>/dev/null
            open \(shellQuote(destination.path))
            rm -rf \(shellQuote(work.path))
            """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script]
        try process.run()
        NSApp.terminate(nil)
    }

    /// La nouvelle app doit satisfaire l'exigence de signature de l'app en cours (même certificat).
    private static func verifySignature(of app: URL) throws {
        var selfCode: SecCode?
        var requirement: SecRequirement?
        var staticCode: SecStaticCode?
        guard SecCodeCopySelf([], &selfCode) == errSecSuccess, let selfCode,
              copyRequirementFromSelf(selfCode, &requirement), let requirement
        else { throw UpdateError.badSignature(L("signature de l'app en cours illisible", "can't read current signature")) }

        var description: CFString?
        SecRequirementCopyString(requirement, [], &description)
        // Une app signée « ad hoc » n'a pas de certificat : son exigence ne vaut que pour elle-même.
        if let text = description as String?, text.contains("cdhash") && !text.contains("certificate") {
            throw UpdateError.badSignature(L("l'app installée est signée ad hoc, lance Tools/creer-certificat.sh",
                                             "the installed app is ad hoc signed, run Tools/creer-certificat.sh"))
        }
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &staticCode) == errSecSuccess, let staticCode else {
            throw UpdateError.badSignature(L("signature absente", "no signature"))
        }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate)
        let result = SecStaticCodeCheckValidity(staticCode, flags, requirement)
        guard result == errSecSuccess else {
            throw UpdateError.badSignature(SecCopyErrorMessageString(result, nil) as String? ?? "\(result)")
        }
    }

    private static func copyRequirementFromSelf(_ code: SecCode, _ requirement: inout SecRequirement?) -> Bool {
        var staticSelf: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticSelf) == errSecSuccess, let staticSelf else { return false }
        return SecCodeCopyDesignatedRequirement(staticSelf, [], &requirement) == errSecSuccess
    }

    private static func shellQuote(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    @discardableResult
    private static func run(_ tool: String, _ arguments: [String]) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            let pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: tool)
            process.arguments = arguments
            process.standardOutput = pipe
            process.standardError = pipe
            process.terminationHandler = { p in
                let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                if p.terminationStatus == 0 {
                    continuation.resume(returning: output)
                } else {
                    continuation.resume(throwing: NSError(domain: "NotchIslandUpdate", code: Int(p.terminationStatus),
                                                          userInfo: [NSLocalizedDescriptionKey: output]))
                }
            }
            do { try process.run() } catch { continuation.resume(throwing: error) }
        }
    }

    // MARK: Lecture du flux (séparée pour être testable)

    struct Release: Equatable {
        let version: String
        /// Page à ouvrir dans le navigateur.
        let pageURL: URL
        /// Fichier .dmg / .zip à installer automatiquement.
        let downloadURL: URL?
        let notes: String?
    }

    nonisolated static func parse(_ data: Data) throws -> Release {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw UpdateError.invalid }
        let rawVersion = (json["version"] as? String) ?? (json["tag_name"] as? String)
        // GitHub : `url` désigne l'API, la page est `html_url`.
        let rawPage = (json["url"] as? String).flatMap { $0.contains("api.github.com") ? nil : $0 }
            ?? (json["html_url"] as? String)
        var download = (json["download"] as? String).flatMap(URL.init(string:))
        if download == nil, let assets = json["assets"] as? [[String: Any]] {
            let urls = assets.compactMap { ($0["browser_download_url"] as? String).flatMap(URL.init(string:)) }
            download = urls.first { $0.pathExtension.lowercased() == "dmg" } ?? urls.first { $0.pathExtension.lowercased() == "zip" }
        }
        guard let rawVersion, let page = (rawPage.flatMap(URL.init(string:)) ?? download) else { throw UpdateError.invalid }
        let version = rawVersion.hasPrefix("v") || rawVersion.hasPrefix("V") ? String(rawVersion.dropFirst()) : rawVersion
        let notes = (json["notes"] as? String) ?? (json["body"] as? String)
        return Release(version: version, pageURL: page, downloadURL: download,
                       notes: notes?.isEmpty == true ? nil : notes)
    }

    /// Compare deux numéros « 1.2.10 » composante par composante (1.10 > 1.9).
    nonisolated static func isNewer(_ candidate: String, than current: String) -> Bool {
        func parts(_ v: String) -> [Int] { v.split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 } }
        let a = parts(candidate), b = parts(current)
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }
}
