import AppKit
import SQLite3

struct NotificationInfo: Equatable, Identifiable {
    let id: Int64
    let bundleID: String
    let title: String
    let subtitle: String?
    let body: String?
    let date: Date
}

/// Notifications reçues (Messages, Mail, Slack…), lues dans la base du Centre de notifications de macOS.
///
/// macOS ne fournit aucune API pour lire les notifications des autres apps. La base
/// `~/Library/Group Containers/group.com.apple.usernoted/db2/db` (SQLite) est lisible avec
/// l'**Accès complet au disque** (déjà demandé pour le mode Concentration). Son format n'est pas
/// documenté et peut changer avec une mise à jour de macOS : tout est donc lu prudemment.
final class NotificationMonitor: NSObject, ObservableObject {
    static let shared = NotificationMonitor()

    /// Apps proposées dans les réglages (identifiant, nom).
    static let knownApps: [(id: String, name: String)] = [
        ("com.apple.MobileSMS", "Messages"),
        ("com.apple.mail", "Mail"),
        ("com.tinyspeck.slackmacgap", "Slack"),
        ("net.whatsapp.WhatsApp", "WhatsApp"),
        ("com.microsoft.teams2", "Microsoft Teams"),
        ("com.hnc.Discord", "Discord"),
        ("ru.keepcoder.Telegram", "Telegram"),
        ("com.apple.FaceTime", "FaceTime"),
    ]

    /// Dernière notification retenue (alerte dans l'île).
    @Published private(set) var latest: NotificationInfo?
    /// La base est lisible (Accès complet au disque accordé).
    @Published private(set) var readable = true

    private var db: OpaquePointer?
    private var lastID: Int64 = -1
    private var timer: Timer?

    private static var databaseURLs: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        var urls = [home.appendingPathComponent("Library/Group Containers/group.com.apple.usernoted/db2/db")]
        // Avant macOS 15 : dans le dossier temporaire de l'utilisateur.
        let darwinUserDir = NSTemporaryDirectory().replacingOccurrences(of: "/T/", with: "/0/")
        urls.append(URL(fileURLWithPath: darwinUserDir).appendingPathComponent("com.apple.notificationcenter/db2/db"))
        return urls
    }

    func start() {
        guard timer == nil else { return }
        poll()
        let t = Timer(timeInterval: 1.5, target: self, selector: #selector(poll), userInfo: nil, repeats: true)
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        close()
        lastID = -1
        latest = nil
    }

    func dismiss() { latest = nil }

    private func open() -> Bool {
        if db != nil { return true }
        for url in Self.databaseURLs where FileManager.default.fileExists(atPath: url.path) {
            var handle: OpaquePointer?
            if sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
               sqlite3_exec(handle, "SELECT 1 FROM record LIMIT 1", nil, nil, nil) == SQLITE_OK {
                db = handle
                return true
            }
            sqlite3_close(handle)
        }
        return false
    }

    private func close() {
        if let db { sqlite3_close(db) }
        db = nil
    }

    @objc private func poll() {
        guard open(), let db else {
            if readable { readable = false }
            return
        }
        if !readable { readable = true }

        // Premier passage : on part de la dernière notification existante, sans rejouer l'historique.
        if lastID < 0 {
            var statement: OpaquePointer?
            defer { sqlite3_finalize(statement) }
            guard sqlite3_prepare_v2(db, "SELECT IFNULL(MAX(rec_id), 0) FROM record", -1, &statement, nil) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_ROW else { close(); return }
            lastID = sqlite3_column_int64(statement, 0)
            return
        }

        let sql = """
            SELECT r.rec_id, a.identifier, r.data FROM record r
            LEFT JOIN app a ON a.app_id = r.app_id
            WHERE r.rec_id > ? ORDER BY r.rec_id
            """
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { close(); return }
        sqlite3_bind_int64(statement, 1, lastID)

        var newest: NotificationInfo?
        while sqlite3_step(statement) == SQLITE_ROW {
            let id = sqlite3_column_int64(statement, 0)
            lastID = max(lastID, id)
            let identifier = sqlite3_column_text(statement, 1).map { String(cString: $0) }
            guard let blob = sqlite3_column_blob(statement, 2) else { continue }
            let data = Data(bytes: blob, count: Int(sqlite3_column_bytes(statement, 2)))
            if let info = Self.decode(id: id, data: data, fallbackBundleID: identifier), Self.accepts(info.bundleID) {
                newest = info
            }
        }
        if let newest { latest = newest }
    }

    /// Lit le plist d'une notification : `app` (identifiant) et `req` → `titl`, `subt`, `body`.
    static func decode(id: Int64, data: Data, fallbackBundleID: String?) -> NotificationInfo? {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return nil }
        let request = plist["req"] as? [String: Any] ?? [:]
        guard let bundleID = (plist["app"] as? String) ?? fallbackBundleID else { return nil }
        let title = (request["titl"] as? String) ?? ""
        let subtitle = request["subt"] as? String
        let body = request["body"] as? String
        guard !title.isEmpty || !(body ?? "").isEmpty else { return nil }
        let date = (plist["date"] as? Double).map { Date(timeIntervalSinceReferenceDate: $0) } ?? Date()
        return NotificationInfo(id: id, bundleID: bundleID,
                                title: title.isEmpty ? (SettingsView.appName(bundleID)) : title,
                                subtitle: subtitle?.isEmpty == true ? nil : subtitle,
                                body: body?.isEmpty == true ? nil : body, date: date)
    }

    /// L'app est choisie dans les réglages et n'est pas ignorée.
    static func accepts(_ bundleID: String) -> Bool {
        let settings = AppSettings.shared
        let id = bundleID.lowercased()
        if settings.ignoredApps.contains(where: { $0.lowercased() == id }) { return false }
        if settings.notificationAllApps { return true }
        return settings.notificationApps.contains { $0.lowercased() == id }
    }
}
