import AppKit

/// Point d'entrée : application "agent" (pas d'icône dans le Dock, juste un item de barre de menus).
@main
enum NotchIslandApp {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}
