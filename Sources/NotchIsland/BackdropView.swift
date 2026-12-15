import SwiftUI
import AppKit

/// Fond dessiné sous la barre de menus selon le style choisi.
struct BackdropView: View {
    @ObservedObject var settings: AppSettings
    let geometry: NotchGeometry
    @ObservedObject private var theme = ThemeCenter.shared

    var body: some View {
        Group {
            switch settings.notchStyle {
            // Chaque fond est noir autour de l'encoche ; la couleur du thème n'apparaît qu'en s'en écartant sur les côtés.
            case .gradient:
                GradientView(settings: settings, notchWidth: geometry.notchWidth)
                    .themeTint(theme, notchWidth: geometry.notchWidth, protectedHeight: geometry.menuBarHeight)
            case .verticalGradient:
                VerticalGradientView(settings: settings)
                    .themeTint(theme, notchWidth: geometry.notchWidth, protectedHeight: geometry.menuBarHeight)
            case .bezel:
                BezelShape(barHeight: geometry.menuBarHeight, radius: CGFloat(settings.bezelRadius))
                    .fill(Color.black)
                    .themeTint(theme, notchWidth: geometry.notchWidth, protectedHeight: geometry.menuBarHeight)
            case .glass:
                ZStack {
                    VisualEffectBlur()
                    Color.black.opacity(settings.glassTint)
                        .themeTint(theme, notchWidth: geometry.notchWidth, protectedHeight: geometry.menuBarHeight)
                }
                // Le masque fait s'effacer le flou ET la teinte ensemble.
                .mask(GlassFadeMask(fade: settings.glassFade))
            default:
                Color.clear
            }
        }
        .ignoresSafeArea()
    }
}

/// Masque vertical du verre fumé : uniforme, sombre en haut, ou inversé (sombre en bas).
struct GlassFadeMask: View {
    let fade: GlassFade

    var body: some View {
        switch fade {
        case .none:
            Color.black
        case .fadeDown, .fadeUp:
            LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
        }
    }

    private var stops: [Gradient.Stop] {
        let steps = 10
        return (0...steps).map { i in
            let t = Double(i) / Double(steps)          // 0 = haut, 1 = bas
            let eased = t * t * (3 - 2 * t)
            let alpha = fade == .fadeDown ? 1 - eased : eased
            return Gradient.Stop(color: .black.opacity(alpha), location: t)
        }
    }
}

/// A : bande noire sur la hauteur de la barre de menus + deux coins arrondis concaves dessous,
/// pour simuler un bord d'écran qui commence sous la barre.
struct BezelShape: Shape {
    var barHeight: CGFloat
    var radius: CGFloat

    var animatableData: CGFloat {
        get { radius }
        set { radius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let bar = min(barHeight, rect.height)
        p.addRect(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: bar))
        let r = min(radius, rect.height - bar, rect.width / 2)
        guard r > 0 else { return p }
        // Coin gauche
        p.move(to: CGPoint(x: rect.minX, y: bar))
        p.addLine(to: CGPoint(x: rect.minX + r, y: bar))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: bar + r), control: CGPoint(x: rect.minX, y: bar))
        p.closeSubpath()
        // Coin droit
        p.move(to: CGPoint(x: rect.maxX, y: bar))
        p.addLine(to: CGPoint(x: rect.maxX - r, y: bar))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: bar + r), control: CGPoint(x: rect.maxX, y: bar))
        p.closeSubpath()
        return p
    }
}

/// C : flou de ce qui se trouve derrière la fenêtre (fond d'écran, fenêtres), en apparence sombre.
struct VisualEffectBlur: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    /// Derrière la fenêtre (île, fonds) ou dans la fenêtre (aperçus des réglages).
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}
