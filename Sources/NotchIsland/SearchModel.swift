import AppKit
import Combine

/// Un résultat de la barre de recherche : une application ou un fichier.
struct SearchResult: Identifiable, Equatable {
    enum Kind: Equatable { case app, file, folder }

    let url: URL
    let name: String
    let kind: Kind

    var id: String { url.path }

    /// Ligne secondaire : « Application », ou le dossier qui contient le fichier.
    var detail: String {
        if kind == .app { return L("Application", "Application") }
        let folder = url.deletingLastPathComponent().path
        let home = NSHomeDirectory()
        return folder.hasPrefix(home) ? "~" + folder.dropFirst(home.count) : folder
    }
}

/// Note d'un nom face à ce que l'utilisateur a tapé, sans tenir compte des accents ni de la casse.
enum SearchMatcher {
    static func normalize(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
    }

    /// 0 : ne correspond pas. Plus la note est haute, plus le résultat monte dans la liste.
    static func score(query: String, in name: String) -> Int {
        let q = normalize(query).trimmingCharacters(in: .whitespaces)
        let n = normalize(name)
        guard !q.isEmpty, !n.isEmpty else { return 0 }
        if n == q { return 1000 }
        // Début du nom : plus le nom est court, plus il est probable que ce soit lui.
        if n.hasPrefix(q) { return 900 - min(n.count - q.count, 100) }
        let words = n.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        if words.contains(where: { $0.hasPrefix(q) }) { return 700 - min(n.count, 100) }
        // Initiales : « vsc » pour Visual Studio Code.
        if words.count > 1, String(words.compactMap(\.first)).hasPrefix(q) { return 600 }
        if n.contains(q) { return 500 - min(n.count, 100) }
        // Lettres dans l'ordre, pas forcément voisines : « ptshp » pour Photoshop.
        guard q.count >= 3 else { return 0 }
        var index = n.startIndex
        var first: String.Index?
        for character in q {
            guard let found = n[index...].firstIndex(of: character) else { return 0 }
            if first == nil { first = found }
            index = n.index(after: found)
        }
        let spread = n.distance(from: first ?? n.startIndex, to: index) - q.count
        return max(300 - spread * 10, 50)
    }
}

/// Applications installées, lues une fois dans les dossiers habituels puis gardées en mémoire.
enum AppIndex {
    struct Entry {
        let url: URL
        /// Nom affiché, traduit par macOS (« Réglages Système »).
        let name: String
        /// Nom du paquet (« System Settings ») : on cherche dans les deux.
        let fileName: String
    }

    static var folders: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        // Safari vit dans un « cryptex », hors de /Applications, depuis macOS 13.
        return ["/Applications", "/System/Applications", "/System/Cryptexes/App/System/Applications",
                "/System/Library/CoreServices/Applications"]
            .map { URL(fileURLWithPath: $0) } + [home.appendingPathComponent("Applications")]
    }

    static func scan() -> [Entry] {
        var entries: [Entry] = []
        var seen = Set<String>()
        func add(_ url: URL) {
            guard seen.insert(url.path).inserted else { return }
            let fileName = url.deletingPathExtension().lastPathComponent
            var name = FileManager.default.displayName(atPath: url.path)
            if name.hasSuffix(".app") { name = String(name.dropLast(4)) }
            entries.append(Entry(url: url, name: name, fileName: fileName))
        }
        func visit(_ folder: URL, depth: Int) {
            let children = (try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
            for child in children {
                if child.pathExtension == "app" {
                    add(child)
                } else if depth > 0, (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                    // Un niveau de sous-dossiers : Utilitaires, suites d'un éditeur…
                    visit(child, depth: depth - 1)
                }
            }
        }
        folders.forEach { visit($0, depth: 1) }
        add(URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"))
        // Deux apps au même nom affiché : le nom du paquet les distingue.
        let counts = Dictionary(entries.map { ($0.name, 1) }, uniquingKeysWith: +)
        return entries.map { entry in
            counts[entry.name, default: 1] > 1 ? Entry(url: entry.url, name: entry.fileName, fileName: entry.fileName) : entry
        }
    }

    static func search(_ query: String, in entries: [Entry], limit: Int) -> [SearchResult] {
        ranked(query, in: entries, limit: limit).map(\.result)
    }

    /// Les meilleures apps avec leur note, pour les classer ensuite parmi les fichiers.
    static func ranked(_ query: String, in entries: [Entry], limit: Int) -> [(result: SearchResult, score: Int)] {
        var scored: [(entry: Entry, score: Int)] = []
        for entry in entries {
            let score = max(SearchMatcher.score(query: query, in: entry.name),
                            SearchMatcher.score(query: query, in: entry.fileName))
            if score > 0 { scored.append((entry, score)) }
        }
        scored.sort { a, b in
            if a.score != b.score { return a.score > b.score }
            return a.entry.name.count < b.entry.name.count
        }
        return scored.prefix(limit).map { (SearchResult(url: $0.entry.url, name: $0.entry.name, kind: .app), $0.score) }
    }
}

/// Barre de recherche de l'île : applications (liste locale) et fichiers (Spotlight, sans autorisation).
@MainActor
final class SearchModel: ObservableObject {
    nonisolated static let maxApps = 4
    nonisolated static let maxFiles = 4
    nonisolated static let maxResults = 6

    /// Le curseur est dans la barre : la fenêtre de l'île reçoit le clavier.
    @Published private(set) var isActive = false
    @Published var query = "" {
        didSet { if query != oldValue { queryChanged() } }
    }
    @Published private(set) var results: [SearchResult] = []
    @Published var selection = 0
    /// 1 pendant un instant à chaque frappe : l'île se gonfle puis reprend sa forme.
    @Published private(set) var bump: CGFloat = 0
    /// Augmente quand il n'y a rien à ouvrir : la barre fait « non » de la tête.
    @Published private(set) var shake = 0
    /// Résultat en cours d'ouverture, le temps de son animation.
    @Published private(set) var launching: String?

    /// Referme l'île (branché par `IslandModel`).
    var onClose: (() -> Void)?

    private var apps: [(result: SearchResult, score: Int)] = []
    private var files: [(result: SearchResult, score: Int)] = []
    private var index: [AppIndex.Entry] = []
    private var indexDate = Date.distantPast
    private var isIndexing = false
    private var metadataQuery: NSMetadataQuery?
    private var queryObserver: NSObjectProtocol?
    private var fileTask: Task<Void, Never>?
    private var bumpTask: Task<Void, Never>?
    private var launchTask: Task<Void, Never>?

    var trimmedQuery: String { query.trimmingCharacters(in: .whitespaces) }

    func begin() {
        guard !isActive else { return }
        isActive = true
        refreshIndexIfNeeded()
    }

    func end() {
        guard isActive || !query.isEmpty else { return }
        isActive = false
        query = ""
        launching = nil
        launchTask?.cancel()
    }

    func move(by offset: Int) {
        guard !results.isEmpty else { return }
        selection = (selection + offset + results.count) % results.count
    }

    /// Échap : efface d'abord le texte, puis referme l'île.
    func cancel() {
        if query.isEmpty { onClose?() } else { query = "" }
    }

    func activateSelection() {
        guard results.indices.contains(selection) else {
            if !trimmedQuery.isEmpty { refuse() }
            return
        }
        activate(results[selection])
    }

    func activate(_ result: SearchResult) {
        guard launching == nil else { return }
        launching = result.id
        if AppSettings.shared.haptics {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
        if result.kind == .app {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.openApplication(at: result.url, configuration: configuration, completionHandler: nil)
        } else {
            NSWorkspace.shared.open(result.url)
        }
        // L'icône a le temps de grossir avant que l'île ne se referme sur elle.
        launchTask?.cancel()
        launchTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 260_000_000)
            guard !Task.isCancelled else { return }
            self?.onClose?()
        }
    }

    private func refuse() {
        shake += 1
        if AppSettings.shared.haptics {
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        }
    }

    // MARK: Recherche

    private func queryChanged() {
        if isActive { pulse() }
        let text = trimmedQuery
        selection = 0
        fileTask?.cancel()
        stopFileQuery()
        guard !text.isEmpty else {
            apps = []
            files = []
            results = []
            return
        }
        apps = AppIndex.ranked(text, in: index, limit: Self.maxApps)
        // Les fichiers de la frappe précédente restent affichés tant qu'ils correspondent encore :
        // la liste ne clignote pas à chaque lettre.
        files = files.compactMap { file in
            let score = SearchMatcher.score(query: text, in: file.result.name)
            return score > 0 ? (file.result, score) : nil
        }
        publish()
        guard text.count >= 2 else { return }
        fileTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 160_000_000)
            guard !Task.isCancelled else { return }
            self?.startFileQuery(text)
        }
    }

    private func publish() {
        let merged = Self.merge(apps: apps, files: files)
        if merged != results {
            results = merged
            selection = min(selection, max(merged.count - 1, 0))
        }
    }

    private func pulse() {
        bump = 1
        bumpTask?.cancel()
        bumpTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 90_000_000)
            guard !Task.isCancelled else { return }
            self?.bump = 0
        }
    }

    private func refreshIndexIfNeeded() {
        guard !isIndexing, Date().timeIntervalSince(indexDate) > 60 else { return }
        isIndexing = true
        Task.detached(priority: .userInitiated) {
            let entries = AppIndex.scan()
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.index = entries
                self.indexDate = Date()
                self.isIndexing = false
                let text = self.trimmedQuery
                if !text.isEmpty {
                    self.apps = AppIndex.ranked(text, in: entries, limit: Self.maxApps)
                    self.publish()
                }
            }
        }
    }

    // MARK: Fichiers (Spotlight)

    private func startFileQuery(_ text: String) {
        let metadata = NSMetadataQuery()
        metadata.predicate = NSPredicate(format: "kMDItemDisplayName CONTAINS[cd] %@", text)
        metadata.searchScopes = [NSMetadataQueryUserHomeScope]
        metadata.sortDescriptors = [NSSortDescriptor(key: kMDItemLastUsedDate as String, ascending: false)]
        queryObserver = NotificationCenter.default.addObserver(
            forName: .NSMetadataQueryDidFinishGathering, object: metadata, queue: .main
        ) { [weak self] notification in
            let finished = ObjectIdentifier(notification.object as AnyObject)
            MainActor.assumeIsolated { self?.fileQueryFinished(finished, text: text) }
        }
        metadataQuery = metadata
        metadata.start()
    }

    private func fileQueryFinished(_ finished: ObjectIdentifier, text: String) {
        guard let metadata = metadataQuery, ObjectIdentifier(metadata) == finished else { return }
        metadata.disableUpdates()
        var found: [(SearchResult, Int)] = []
        // Les plus récemment ouverts d'abord ; on n'en lit qu'une poignée.
        for position in 0..<min(metadata.resultCount, 80) {
            guard let item = metadata.result(at: position) as? NSMetadataItem,
                  let path = item.value(forAttribute: NSMetadataItemPathKey) as? String,
                  Self.isUserFile(path) else { continue }
            let url = URL(fileURLWithPath: path)
            let name = (item.value(forAttribute: NSMetadataItemDisplayNameKey) as? String) ?? url.lastPathComponent
            let type = item.value(forAttribute: NSMetadataItemContentTypeKey) as? String
            let score = SearchMatcher.score(query: text, in: name)
            guard score > 0 else { continue }
            found.append((SearchResult(url: url, name: name, kind: type == "public.folder" ? .folder : .file), score))
        }
        stopFileQuery()
        // Tri stable : à note égale, l'ordre de Spotlight (dernière ouverture) est conservé.
        var ranked = Array(found.enumerated())
        ranked.sort { a, b in
            if a.element.1 != b.element.1 { return a.element.1 > b.element.1 }
            return a.offset < b.offset
        }
        files = ranked.prefix(Self.maxFiles).map { ($0.element.0, $0.element.1) }
        publish()
    }

    private func stopFileQuery() {
        if let queryObserver { NotificationCenter.default.removeObserver(queryObserver) }
        queryObserver = nil
        metadataQuery?.stop()
        metadataQuery = nil
    }

    /// Une seule liste, de la meilleure correspondance à la moins bonne. À note voisine une app passe
    /// devant un fichier : c'est le plus souvent elle qu'on veut lancer.
    nonisolated static func merge(apps: [(result: SearchResult, score: Int)],
                                  files: [(result: SearchResult, score: Int)]) -> [SearchResult] {
        let all = apps.map { ($0.result, $0.score + 150) } + files.map { ($0.result, $0.score) }
        var ranked = Array(all.enumerated())
        ranked.sort { a, b in
            if a.element.1 != b.element.1 { return a.element.1 > b.element.1 }
            return a.offset < b.offset
        }
        return ranked.prefix(maxResults).map { $0.element.0 }
    }

    /// Écarte les apps (cherchées à part), la Bibliothèque et tout ce qui est caché.
    nonisolated static func isUserFile(_ path: String) -> Bool {
        let components = path.split(separator: "/")
        if components.contains(where: { $0.hasPrefix(".") || $0.hasSuffix(".app") }) { return false }
        return !components.contains("Library")
    }
}
