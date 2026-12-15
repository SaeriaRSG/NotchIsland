// Affiche les mesures de l'encoche telles que macOS les donne, pour comprendre un décalage d'un pixel
// entre l'île et l'encoche physique sur un Mac donné.
// Lancer :  swift Tools/diagnostic-encoche.swift
import AppKit

for (index, screen) in NSScreen.screens.enumerated() {
    let scale = screen.backingScaleFactor
    let frame = screen.frame
    print("Écran \(index + 1) : \(screen.localizedName)")
    print("  taille en points      : \(frame.width) x \(frame.height)")
    print("  échelle               : \(scale)")
    if let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID {
        let mm = CGDisplayScreenSize(id)
        print("  taille physique       : \(Int(mm.width)) x \(Int(mm.height)) mm, soit \(String(format: "%.1f", Double((mm.width * mm.width + mm.height * mm.height).squareRoot()) / 25.4)) pouces")
    }
    if let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
       let mode = CGDisplayCopyDisplayMode(id) {
        print("  image calculée        : \(mode.pixelWidth) x \(mode.pixelHeight) px")
    }
    let top = screen.safeAreaInsets.top
    print("  safeAreaInsets.top    : \(top) pt, soit \(top * scale) px calculés")
    if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
        print("  zone à gauche         : \(left)")
        print("  zone à droite         : \(right)")
        print("  largeur de l'encoche  : \(frame.width - left.width - right.width) pt")
    } else {
        print("  pas d'encoche sur cet écran")
    }
    print("  barre de menus        : \(frame.maxY - screen.visibleFrame.maxY) pt")
    print("  épaisseur NSStatusBar : \(NSStatusBar.system.thickness) pt")
    print("")
}
