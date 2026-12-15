import Testing
import Foundation
@testable import NotchIsland

@Suite("Mises à jour")
struct UpdateCheckerTests {
    @Test func compareVersions() {
        #expect(UpdateChecker.isNewer("1.1.0", than: "1.0.0"))
        #expect(UpdateChecker.isNewer("1.10", than: "1.9"))
        #expect(UpdateChecker.isNewer("2", than: "1.9.9"))
        #expect(!UpdateChecker.isNewer("1.0", than: "1.0.0"))
        #expect(!UpdateChecker.isNewer("1.0.0", than: "1.0.1"))
    }

    @Test func parseSimpleFeed() throws {
        let data = Data(#"{"version": "1.2.0", "download": "https://example.com/NotchIsland.dmg", "url": "https://example.com/", "notes": "Nouveautés"}"#.utf8)
        let release = try UpdateChecker.parse(data)
        #expect(release.version == "1.2.0")
        #expect(release.downloadURL?.absoluteString == "https://example.com/NotchIsland.dmg")
        #expect(release.pageURL.absoluteString == "https://example.com/")
        #expect(release.notes == "Nouveautés")
    }

    @Test func parseGitHubRelease() throws {
        let data = Data(#"""
            {"tag_name": "v1.3.0", "url": "https://api.github.com/repos/a/b/releases/1",
             "html_url": "https://github.com/a/b/releases/tag/v1.3.0", "body": "",
             "assets": [{"browser_download_url": "https://github.com/a/b/releases/download/v1.3.0/latest.json"},
                        {"browser_download_url": "https://github.com/a/b/releases/download/v1.3.0/NotchIsland.dmg"}]}
            """#.utf8)
        let release = try UpdateChecker.parse(data)
        #expect(release.version == "1.3.0")
        #expect(release.pageURL.host == "github.com")
        #expect(release.downloadURL?.lastPathComponent == "NotchIsland.dmg")
        #expect(release.notes == nil)
    }

    @Test func releaseWithoutDownload() throws {
        let release = try UpdateChecker.parse(Data(#"{"version": "2.0", "url": "https://example.com/"}"#.utf8))
        #expect(release.downloadURL == nil)
    }

    @Test func rejectInvalidFeed() {
        #expect(throws: (any Error).self) { try UpdateChecker.parse(Data("[]".utf8)) }
        #expect(throws: (any Error).self) { try UpdateChecker.parse(Data(#"{"version": "1.0"}"#.utf8)) }
    }
}

@Suite("Presse-papiers")
struct ClipboardTests {
    @Test func newestFirstWithoutDuplicates() {
        var list: [String] = []
        list = ClipboardMonitor.inserting("a", into: list)
        list = ClipboardMonitor.inserting("b", into: list)
        list = ClipboardMonitor.inserting("a", into: list)
        #expect(list == ["a", "b"])
    }

    @Test func ignoresBlankText() {
        #expect(ClipboardMonitor.inserting("   \n", into: ["x"]) == ["x"])
    }

    @Test func keepsAtMostCapacity() {
        var list: [String] = []
        for i in 0..<10 { list = ClipboardMonitor.inserting("\(i)", into: list) }
        #expect(list.count == ClipboardMonitor.capacity)
        #expect(list.first == "9")
    }
}

@Suite("Téléchargements")
struct DownloadTests {
    @Test func temporaryNames() {
        #expect(DownloadMonitor.finalName(forTemporary: "photo.jpg.crdownload") == "photo.jpg")
        #expect(DownloadMonitor.finalName(forTemporary: "archive.zip.download") == "archive.zip")
        #expect(DownloadMonitor.finalName(forTemporary: "film.mkv.part") == "film.mkv")
        #expect(DownloadMonitor.finalName(forTemporary: "rapport.pdf") == nil)
        #expect(DownloadMonitor.finalName(forTemporary: ".com.google.Chrome.abc.crdownload") == nil)
    }
}

@Suite("Divers")
struct MiscTests {
    @Test func weatherSymbols() {
        #expect(WeatherMonitor.symbol(code: 0, isDay: true) == "sun.max.fill")
        #expect(WeatherMonitor.symbol(code: 0, isDay: false) == "moon.stars.fill")
        #expect(WeatherMonitor.symbol(code: 63, isDay: true) == "cloud.rain.fill")
        #expect(WeatherMonitor.symbol(code: 95, isDay: true) == "cloud.bolt.rain.fill")
    }

    @Test func hotKeysAreDistinct() {
        let combos = HotKeyChoice.allCases.compactMap(\.combo).map { "\($0.keyCode)-\($0.modifiers)" }
        #expect(Set(combos).count == combos.count)
        #expect(HotKeyChoice.none.combo == nil)
    }

    @Test func gradientBarWidth() {
        #expect(GradientView.barWidth(screenWidth: 1500, notchWidth: 200, reach: 0) == 200)
        #expect(GradientView.barWidth(screenWidth: 1500, notchWidth: 200, reach: 1) == 1500)
        #expect(GradientView.barWidth(screenWidth: 1500, notchWidth: 200, reach: 0.5) == 850)
        #expect(GradientView.barWidth(screenWidth: 1500, notchWidth: 200, reach: 3) == 1500)
    }

    @Test func meetingCountdown() {
        let now = Date()
        func meeting(in seconds: TimeInterval) -> MeetingInfo {
            MeetingInfo(id: "x", title: "R", start: now.addingTimeInterval(seconds),
                        end: now.addingTimeInterval(seconds + 1800), joinURL: nil, color: nil)
        }
        #expect(MeetingFormat.countdown(meeting(in: 290), now: now) == "5 min")
        #expect(MeetingFormat.countdown(meeting(in: 3900), now: now) == "1 h 05")
    }
}
