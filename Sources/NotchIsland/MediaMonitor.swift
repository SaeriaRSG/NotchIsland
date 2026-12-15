import AppKit
import Combine

struct Track {
    enum Source { case adapter, mediaRemote, music, spotify }
    var title: String
    var artist: String
    var album: String
    var duration: Double?
    var artwork: NSImage?
    var source: Source
    /// App qui joue (ex. com.google.Chrome pour YouTube), quand elle est connue.
    var bundleID: String? = nil
}

/// Pont vers le framework privé MediaRemote (lecture en cours "système").
/// Sur macOS 15.4+ Apple bloque la lecture des infos pour les apps tierces : on garde alors
/// les notifications Music / Spotify comme source de secours.
final class MediaRemote {
    typealias GetInfoFn = @convention(c) (DispatchQueue, @escaping @convention(block) (NSDictionary?) -> Void) -> Void
    typealias GetIsPlayingFn = @convention(c) (DispatchQueue, @escaping @convention(block) (Bool) -> Void) -> Void
    typealias RegisterFn = @convention(c) (DispatchQueue) -> Void
    typealias SendCommandFn = @convention(c) (UInt32, NSDictionary?) -> Bool

    let getNowPlayingInfo: GetInfoFn
    let getIsPlaying: GetIsPlayingFn
    let registerForNotifications: RegisterFn
    let sendCommand: SendCommandFn

    private init(getNowPlayingInfo: GetInfoFn, getIsPlaying: GetIsPlayingFn,
                 registerForNotifications: RegisterFn, sendCommand: SendCommandFn) {
        self.getNowPlayingInfo = getNowPlayingInfo
        self.getIsPlaying = getIsPlaying
        self.registerForNotifications = registerForNotifications
        self.sendCommand = sendCommand
    }

    static func load() -> MediaRemote? {
        let url = URL(fileURLWithPath: "/System/Library/PrivateFrameworks/MediaRemote.framework") as CFURL
        guard let bundle = CFBundleCreate(kCFAllocatorDefault, url) else { return nil }
        func symbol(_ name: String) -> UnsafeMutableRawPointer? {
            CFBundleGetFunctionPointerForName(bundle, name as CFString)
        }
        guard let info = symbol("MRMediaRemoteGetNowPlayingInfo"),
              let playing = symbol("MRMediaRemoteGetNowPlayingApplicationIsPlaying"),
              let register = symbol("MRMediaRemoteRegisterForNowPlayingNotifications"),
              let command = symbol("MRMediaRemoteSendCommand") else { return nil }
        return MediaRemote(
            getNowPlayingInfo: unsafeBitCast(info, to: GetInfoFn.self),
            getIsPlaying: unsafeBitCast(playing, to: GetIsPlayingFn.self),
            registerForNotifications: unsafeBitCast(register, to: RegisterFn.self),
            sendCommand: unsafeBitCast(command, to: SendCommandFn.self))
    }

    // Codes de commande MediaRemote
    static let togglePlayPause: UInt32 = 2
    static let nextTrack: UInt32 = 4
    static let previousTrack: UInt32 = 5
}

final class MediaMonitor: NSObject, ObservableObject {
    @Published private(set) var track: Track? {
        didSet {
            if track?.artwork !== oldValue?.artwork {
                accent = track?.artwork?.islandAccentColor
            }
            if track?.bundleID != oldValue?.bundleID {
                appIcon = track?.bundleID.flatMap(Self.icon(forBundleID:))
            }
        }
    }
    @Published private(set) var isPlaying = false
    /// Couleur dominante de la pochette (égaliseur, barre de progression), comme sur iPhone.
    @Published private(set) var accent: NSColor?
    /// Icône de l'app qui joue (affichée quand il n'y a pas de pochette).
    @Published private(set) var appIcon: NSImage?

    // Pont MediaRemote via /usr/bin/perl (macOS 15.4+)
    private var adapterProcess: Process?
    private var adapterInput: FileHandle?
    private var adapterBuffer = Data()
    private var adapterActive = false
    private var adapterFailures = 0

    private var elapsedBase: Double?
    private var elapsedStamp = Date()
    private let mediaRemote = MediaRemote.load()
    private var mediaRemoteWorks = false

    static let musicID = "com.apple.Music"
    static let spotifyID = "com.spotify.client"

    /// App à ouvrir au clic sur l'activité média.
    var sourceBundleID: String? {
        guard let track else { return nil }
        if let bundleID = track.bundleID, !bundleID.isEmpty { return bundleID }
        switch track.source {
        case .music: return Self.musicID
        case .spotify: return Self.spotifyID
        default: return nil
        }
    }

    func start() {
        startAdapter()
        if let mr = mediaRemote {
            mr.registerForNotifications(DispatchQueue.main)
            let nc = NotificationCenter.default
            nc.addObserver(self, selector: #selector(mediaRemoteChanged),
                           name: Notification.Name("kMRMediaRemoteNowPlayingInfoDidChangeNotification"), object: nil)
            nc.addObserver(self, selector: #selector(mediaRemoteChanged),
                           name: Notification.Name("kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification"), object: nil)
            fetchMediaRemote()
        }
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(self, selector: #selector(musicChanged(_:)),
                        name: Notification.Name("com.apple.Music.playerInfo"), object: nil)
        dnc.addObserver(self, selector: #selector(spotifyChanged(_:)),
                        name: Notification.Name("com.spotify.client.PlaybackStateChanged"), object: nil)
    }

    /// Position de lecture estimée à une date donnée.
    func elapsed(at date: Date) -> Double? {
        guard let base = elapsedBase else { return nil }
        return isPlaying ? base + date.timeIntervalSince(elapsedStamp) : base
    }

    // MARK: Commandes

    func togglePlayPause() {
        send(command: MediaRemote.togglePlayPause, script: "playpause")
        if track?.source != .mediaRemote { freezeElapsed(); isPlaying.toggle() }
    }
    func next() { send(command: MediaRemote.nextTrack, script: "next track") }
    func previous() { send(command: MediaRemote.previousTrack, script: "previous track") }

    private func send(command: UInt32, script: String) {
        switch track?.source {
        case .adapter?:
            let word: String
            switch command {
            case MediaRemote.nextTrack: word = "next"
            case MediaRemote.previousTrack: word = "prev"
            default: word = "toggle"
            }
            adapterInput?.write(Data((word + "\n").utf8))
        case .spotify?:
            AppleScriptRunner.run("tell application id \"\(Self.spotifyID)\" to \(script)")
        case .music?:
            AppleScriptRunner.run("tell application id \"\(Self.musicID)\" to \(script)")
        default:
            _ = mediaRemote?.sendCommand(command, nil)
        }
    }

    private func freezeElapsed() {
        if let e = elapsed(at: Date()) { elapsedBase = e; elapsedStamp = Date() }
    }

    // MARK: MediaRemote

    @objc private func mediaRemoteChanged() { fetchMediaRemote() }

    private func fetchMediaRemote() {
        guard !adapterActive, let mr = mediaRemote else { return }
        mr.getNowPlayingInfo(DispatchQueue.main) { [weak self] dict in
            self?.applyMediaRemote(dict as? [String: Any] ?? [:])
        }
        mr.getIsPlaying(DispatchQueue.main) { [weak self] playing in
            guard let self, self.track?.source == .mediaRemote else { return }
            if self.isPlaying != playing { self.freezeElapsed(); self.isPlaying = playing }
        }
    }

    private func applyMediaRemote(_ info: [String: Any]) {
        let title = info["kMRMediaRemoteNowPlayingInfoTitle"] as? String ?? ""
        guard !title.isEmpty else {
            if mediaRemoteWorks, track?.source == .mediaRemote {
                track = nil; isPlaying = false; elapsedBase = nil
            }
            return
        }
        mediaRemoteWorks = true
        let artist = info["kMRMediaRemoteNowPlayingInfoArtist"] as? String ?? ""
        let album = info["kMRMediaRemoteNowPlayingInfoAlbum"] as? String ?? ""
        let sameTrack = track?.title == title && track?.artist == artist
        var artwork: NSImage?
        if let data = info["kMRMediaRemoteNowPlayingInfoArtworkData"] as? Data { artwork = NSImage(data: data) }
        if artwork == nil, sameTrack { artwork = track?.artwork }
        track = Track(title: title, artist: artist, album: album,
                      duration: info["kMRMediaRemoteNowPlayingInfoDuration"] as? Double,
                      artwork: artwork, source: .mediaRemote)
        if let e = info["kMRMediaRemoteNowPlayingInfoElapsedTime"] as? Double {
            elapsedBase = e
            elapsedStamp = info["kMRMediaRemoteNowPlayingInfoTimestamp"] as? Date ?? Date()
        }
        if let rate = info["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? Double {
            isPlaying = rate > 0
        }
    }

    // MARK: Music / Spotify (notifications distribuées, sans permission)

    @objc private func musicChanged(_ note: Notification) { applyPlayerInfo(note.userInfo ?? [:], source: .music) }
    @objc private func spotifyChanged(_ note: Notification) { applyPlayerInfo(note.userInfo ?? [:], source: .spotify) }

    private func applyPlayerInfo(_ info: [AnyHashable: Any], source: Track.Source) {
        // Si le pont ou MediaRemote fonctionnent, ils couvrent déjà ces apps.
        if adapterActive { return }
        if mediaRemoteWorks { fetchMediaRemote(); return }

        let state = info["Player State"] as? String ?? ""
        if state == "Stopped" {
            if track?.source == source { track = nil; isPlaying = false; elapsedBase = nil }
            return
        }
        let title = info["Name"] as? String ?? ""
        guard !title.isEmpty else { return }
        let playing = state == "Playing"
        // Une autre app joue déjà : on ignore la mise en pause de celle-ci.
        if !playing, let current = track, current.source != source, isPlaying { return }

        let artist = info["Artist"] as? String ?? ""
        let album = info["Album"] as? String ?? ""
        let durationMs = (info["Total Time"] as? Double) ?? (info["Duration"] as? Double)
        let sameTrack = track?.title == title && track?.artist == artist && track?.source == source

        track = Track(title: title, artist: artist, album: album,
                      duration: durationMs.map { $0 / 1000 },
                      artwork: sameTrack ? track?.artwork : nil,
                      source: source)
        isPlaying = playing

        if let position = info["Playback Position"] as? Double {
            elapsedBase = position; elapsedStamp = Date()
        } else {
            refreshPosition(source: source)
        }
        if track?.artwork == nil { fetchArtwork(source: source, title: title) }
    }

    private func isRunning(_ bundleID: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    private func refreshPosition(source: Track.Source) {
        let id = source == .spotify ? Self.spotifyID : Self.musicID
        guard isRunning(id),
              let result = AppleScriptRunner.run("tell application id \"\(id)\" to get player position") else { return }
        elapsedBase = result.doubleValue
        elapsedStamp = Date()
    }

    private func fetchArtwork(source: Track.Source, title: String) {
        switch source {
        case .music:
            guard isRunning(Self.musicID),
                  let result = AppleScriptRunner.run(
                    "tell application id \"\(Self.musicID)\" to get raw data of artwork 1 of current track"),
                  let image = NSImage(data: result.data) else { return }
            setArtwork(image, for: title)
        case .spotify:
            guard isRunning(Self.spotifyID),
                  let result = AppleScriptRunner.run(
                    "tell application id \"\(Self.spotifyID)\" to get artwork url of current track"),
                  let string = result.stringValue, let url = URL(string: string) else { return }
            URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
                guard let data, let image = NSImage(data: data) else { return }
                DispatchQueue.main.async { self?.setArtwork(image, for: title) }
            }.resume()
        case .mediaRemote, .adapter:
            break
        }
    }

    // MARK: Pont MediaRemote (perl)

    func stop() {
        adapterProcess?.terminate()
        adapterProcess = nil
    }

    private func startAdapter() {
        guard let resources = Bundle.main.resourceURL else { return }
        let script = resources.appendingPathComponent("mediaremote-adapter.pl")
        let library = resources.appendingPathComponent("MediaRemoteAdapter.dylib")
        guard FileManager.default.fileExists(atPath: script.path),
              FileManager.default.fileExists(atPath: library.path) else { return }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [script.path, library.path]
        let output = Pipe()
        let input = Pipe()
        process.standardOutput = output
        process.standardInput = input
        process.standardError = FileHandle.nullDevice

        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil; return }
            DispatchQueue.main.async { self?.consumeAdapter(data) }
        }
        process.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async { self?.adapterTerminated() }
        }
        do {
            try process.run()
            adapterProcess = process
            adapterInput = input.fileHandleForWriting
        } catch {
            adapterProcess = nil
        }
    }

    private func adapterTerminated() {
        let wasActive = adapterActive
        adapterActive = false
        adapterProcess = nil
        adapterInput = nil
        adapterBuffer.removeAll()
        if track?.source == .adapter { track = nil; isPlaying = false; elapsedBase = nil }
        adapterFailures = wasActive ? 0 : adapterFailures + 1
        // Relance automatique, sauf s'il échoue dès le départ plusieurs fois (repli sur Musique / Spotify).
        guard adapterFailures < 3 else { fetchMediaRemote(); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.startAdapter() }
    }

    private func consumeAdapter(_ data: Data) {
        adapterBuffer.append(data)
        while let newline = adapterBuffer.firstIndex(of: 0x0A) {
            let line = adapterBuffer.subdata(in: adapterBuffer.startIndex..<newline)
            adapterBuffer.removeSubrange(adapterBuffer.startIndex...newline)
            guard let object = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] else { continue }
            handleAdapter(object)
        }
    }

    private func handleAdapter(_ object: [String: Any]) {
        switch object["type"] as? String {
        case "ready":
            adapterActive = true
            adapterFailures = 0
            if track?.source == .mediaRemote { track = nil }
        case "info":
            adapterActive = true
            let title = object["title"] as? String ?? ""
            if object["empty"] as? Bool == true || title.isEmpty {
                if track?.source == .adapter || track?.source == .mediaRemote {
                    track = nil; isPlaying = false; elapsedBase = nil
                }
                return
            }
            let artist = object["artist"] as? String ?? ""
            let sameTrack = track?.title == title && track?.artist == artist && track?.source == .adapter
            var artwork: NSImage?
            if let base64 = object["artwork"] as? String, let data = Data(base64Encoded: base64) {
                artwork = NSImage(data: data)
            }
            if artwork == nil, sameTrack { artwork = track?.artwork }
            let duration = (object["duration"] as? Double).flatMap { $0 > 0 ? $0 : nil }
            track = Track(title: title, artist: artist, album: object["album"] as? String ?? "",
                          duration: duration, artwork: artwork, source: .adapter,
                          bundleID: object["bundle"] as? String)
            if let elapsed = object["elapsed"] as? Double {
                elapsedBase = elapsed
                if let stamp = object["timestamp"] as? Double {
                    elapsedStamp = Date(timeIntervalSince1970: stamp)
                } else {
                    elapsedStamp = Date()
                }
            } else if !sameTrack {
                elapsedBase = nil
            }
            if let rate = object["rate"] as? Double { isPlaying = rate > 0 }
        case "playing":
            guard let playing = object["playing"] as? Bool, track?.source == .adapter, playing != isPlaying else { return }
            freezeElapsed()
            isPlaying = playing
        default:
            break
        }
    }

    private static func icon(forBundleID bundleID: String) -> NSImage? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    private func setArtwork(_ image: NSImage, for title: String) {
        guard var current = track, current.title == title else { return }
        current.artwork = image
        track = current
    }
}

/// Exécution d'AppleScript (thread principal). Déclenche la demande d'autorisation "Automatisation" la 1re fois.
enum AppleScriptRunner {
    private static var cache: [String: NSAppleScript] = [:]

    @discardableResult
    static func run(_ source: String) -> NSAppleEventDescriptor? {
        let script: NSAppleScript
        if let cached = cache[source] {
            script = cached
        } else {
            guard let compiled = NSAppleScript(source: source) else { return nil }
            cache[source] = compiled
            script = compiled
        }
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        return error == nil ? result : nil
    }
}

extension NSImage {
    /// Couleur moyenne de l'image, éclaircie et saturée pour rester lisible sur le noir de l'île.
    var islandAccentColor: NSColor? {
        guard let cgImage = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        let drawn: Bool = pixel.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8,
                                          bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        guard drawn else { return nil }
        let base = NSColor(deviceRed: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255,
                           blue: CGFloat(pixel[2]) / 255, alpha: 1)
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        base.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        if saturation < 0.12 { return NSColor(white: 0.92, alpha: 1) }   // pochette grise → blanc
        return NSColor(deviceHue: hue, saturation: min(saturation * 1.3, 0.85),
                       brightness: max(brightness, 0.85), alpha: 1)
    }
}
