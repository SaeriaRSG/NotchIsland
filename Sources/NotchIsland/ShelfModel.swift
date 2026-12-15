import AppKit
import UniformTypeIdentifiers

/// Étagère de fichiers : on glisse des fichiers sur l'île pour les garder sous la main,
/// les ressortir par glisser-déposer ou les envoyer par AirDrop.
final class ShelfModel: ObservableObject {
    @Published private(set) var items: [URL] = []
    /// Un glisser-déposer est en cours quelque part à l'écran.
    @Published var isDragging = false
    /// Le glisser-déposer survole l'île.
    @Published var isTargeted = false

    private let maxItems = 12

    func add(_ urls: [URL]) {
        for url in urls where !items.contains(url) {
            items.append(url)
        }
        if items.count > maxItems { items.removeFirst(items.count - maxItems) }
    }

    func remove(_ url: URL) {
        items.removeAll { $0 == url }
    }

    func clear() {
        items.removeAll()
    }

    func airDrop() {
        guard !items.isEmpty else { return }
        NSSharingService(named: .sendViaAirDrop)?.perform(withItems: items)
    }

    /// Récupère les fichiers d'un dépôt SwiftUI.
    func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        let type = UTType.fileURL.identifier
        let accepted = providers.filter { $0.hasItemConformingToTypeIdentifier(type) }
        guard !accepted.isEmpty else { return false }
        for provider in accepted {
            provider.loadItem(forTypeIdentifier: type, options: nil) { [weak self] item, _ in
                var url: URL?
                if let data = item as? Data { url = URL(dataRepresentation: data, relativeTo: nil) }
                if url == nil, let direct = item as? URL { url = direct }
                guard let url else { return }
                DispatchQueue.main.async { self?.add([url]) }
            }
        }
        return true
    }
}
