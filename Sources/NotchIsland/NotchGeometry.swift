import AppKit

/// Dimensions de l'encoche et de la barre de menus pour un écran donné.
struct NotchGeometry {
    let screenFrame: CGRect
    let hasNotch: Bool
    let notchWidth: CGFloat
    let notchHeight: CGFloat
    let menuBarHeight: CGFloat

    /// Marge de départ sous l'encoche, selon la machine. Sur les MacBook Air (dalles de 13,6 et 15,3 pouces),
    /// macOS annonce une encoche un peu plus courte que la vraie : la pilule laisserait dépasser un pixel
    /// d'encoche sous ses ailes. Les MacBook Pro (14,2 et 16,2 pouces) n'ont pas ce défaut : aucune marge.
    static var suggestedCoverMargin: Double {
        guard let inches = builtInDiagonalInches else { return 0 }
        return (13.0...13.9).contains(inches) || (14.8...15.7).contains(inches) ? 1 : 0
    }

    /// Diagonale de l'écran intégré à encoche, en pouces, d'après ses dimensions physiques.
    static var builtInDiagonalInches: Double? {
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }),
              let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        else { return nil }
        let size = CGDisplayScreenSize(id)
        guard size.width > 0, size.height > 0 else { return nil }
        return Double((size.width * size.width + size.height * size.height).squareRoot()) / 25.4
    }

    init(screen: NSScreen) {
        screenFrame = screen.frame
        let topInset = screen.safeAreaInsets.top
        if topInset > 0,
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea {
            hasNotch = true
            notchWidth = screen.frame.width - left.width - right.width
            // En résolution « mise à l'échelle » (réglage par défaut du MacBook Air), l'encoche ne tombe pas sur
            // un nombre entier de points et macOS arrondit sa hauteur : on garde la plus grande des mesures
            // disponibles, arrondie au pixel supérieur, pour ne jamais être plus court que l'encoche physique.
            let scale = max(screen.backingScaleFactor, 1)
            let measured = max(topInset, left.height, right.height)
            notchHeight = (measured * scale).rounded(.up) / scale
            menuBarHeight = notchHeight
        } else {
            // Écran sans encoche : on simule une encoche virtuelle de la hauteur de la barre de menus.
            hasNotch = false
            let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
            menuBarHeight = menuBar > 0 ? menuBar : NSStatusBar.system.thickness
            notchWidth = 190
            notchHeight = max(menuBarHeight, 24)
        }
    }
}
