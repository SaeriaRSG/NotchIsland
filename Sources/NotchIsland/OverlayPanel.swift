import AppKit
import SwiftUI

/// Fenêtre sans bordure, transparente, présente sur tous les bureaux, qui ne vole jamais le focus.
final class OverlayPanel: NSPanel {
    /// - Parameter hidesInMissionControl: `.transient` → macOS masque lui-même la fenêtre pendant Mission Control /
    ///   Exposé, avec la même animation (suivant le geste à 3 doigts) que les icônes de la barre de menus.
    ///   Sinon `.stationary` : la fenêtre reste affichée et immobile.
    init(fullScreenAuxiliary: Bool, hidesInMissionControl: Bool = false) {
        super.init(contentRect: .zero,
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered,
                   defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isMovable = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        animationBehavior = .none
        var behavior: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .ignoresCycle]
        behavior.insert(hidesInMissionControl ? .transient : .stationary)
        if fullScreenAuxiliary { behavior.insert(.fullScreenAuxiliary) }
        collectionBehavior = behavior
    }

    /// Vrai seulement pendant une saisie dans la barre de recherche : le reste du temps l'île ne prend jamais le clavier.
    var allowsKey = false
    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }

    // Autorise le placement par-dessus la barre de menus / l'encoche.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// NSHostingView qui accepte le premier clic (les boutons répondent sans activer l'app).
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
