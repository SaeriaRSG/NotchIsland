import Foundation

struct DownloadItem: Equatable, Identifiable {
    let id: String          // chemin du fichier temporaire
    let name: String        // nom final du fichier
    let bytes: Int64        // taille déjà reçue
    let startedAt: Date
}

/// Téléchargements en cours dans ~/Téléchargements, repérés à leurs fichiers temporaires :
/// Safari « .download », Chrome / Edge / Brave / Arc « .crdownload », Firefox « .part ».
/// Les navigateurs ne publient pas la taille totale : on affiche la quantité reçue et le débit.
final class DownloadMonitor: NSObject, ObservableObject {
    static let shared = DownloadMonitor()

    @Published private(set) var active: [DownloadItem] = []
    /// Débit approximatif (octets / s) du téléchargement principal.
    @Published private(set) var bytesPerSecond: Double = 0
    /// Nom et chemin du dernier fichier terminé (alerte éphémère).
    @Published private(set) var finished: (name: String, url: URL, at: Date)?

    private static let suffixes = [".download", ".crdownload", ".part"]
    private var timer: Timer?
    private var started: [String: Date] = [:]
    private var lastSample: (bytes: Int64, at: Date)?
    private let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first

    func start() {
        guard timer == nil else { return }
        poll()
        let t = Timer(timeInterval: 1.0, target: self, selector: #selector(poll), userInfo: nil, repeats: true)
        t.tolerance = 0.3
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if !active.isEmpty { active = [] }
    }

    /// Nom final d'un fichier temporaire (« photo.jpg.crdownload » → « photo.jpg »), ou nil si ce n'en est pas un.
    static func finalName(forTemporary name: String) -> String? {
        guard let suffix = suffixes.first(where: { name.hasSuffix($0) }) else { return nil }
        var base = String(name.dropLast(suffix.count))
        // Chrome nomme parfois « Unconfirmed 12345.crdownload » avant de connaître le nom.
        if base.hasPrefix(".com.google.Chrome.") { return nil }
        if base.isEmpty { base = name }
        return base
    }

    @objc private func poll() {
        guard let folder,
              let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return }
        let now = Date()
        var items: [DownloadItem] = []
        for name in names {
            guard let final = Self.finalName(forTemporary: name) else { continue }
            let url = folder.appendingPathComponent(name)
            let start = started[url.path] ?? now
            started[url.path] = start
            items.append(DownloadItem(id: url.path, name: final, bytes: Self.size(of: url), startedAt: start))
        }
        items.sort { $0.startedAt < $1.startedAt }

        // Fichiers temporaires disparus : si le fichier final existe, le téléchargement est terminé.
        let gone = Set(active.map(\.id)).subtracting(items.map(\.id))
        for path in gone {
            started[path] = nil
            if let item = active.first(where: { $0.id == path }) {
                let finalURL = folder.appendingPathComponent(item.name)
                if FileManager.default.fileExists(atPath: finalURL.path) {
                    finished = (item.name, finalURL, now)
                }
            }
        }

        if let main = items.first {
            if let last = lastSample, now.timeIntervalSince(last.at) > 0.2, main.bytes >= last.bytes {
                let instant = Double(main.bytes - last.bytes) / now.timeIntervalSince(last.at)
                bytesPerSecond = bytesPerSecond == 0 ? instant : bytesPerSecond * 0.6 + instant * 0.4
            }
            lastSample = (main.bytes, now)
        } else {
            lastSample = nil
            if bytesPerSecond != 0 { bytesPerSecond = 0 }
        }
        if items != active { active = items }
    }

    /// Taille d'un fichier, ou de tout le contenu d'un paquet « .download » de Safari.
    private static func size(of url: URL) -> Int64 {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { return 0 }
        if !isDir.boolValue {
            return (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        }
        var total: Int64 = 0
        let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey])
        while let file = enumerator?.nextObject() as? URL {
            total += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return total
    }

    static func format(bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
