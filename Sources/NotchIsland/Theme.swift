import SwiftUI
import AppKit
import Combine

// Thèmes de l'île et des fonds.
//
// Un thème = une **matière** (noir mat, verre dépoli, Liquid Glass) + une **couleur** facultative, plus
// quelques réglages (force de la couleur, transparence du verre, contour lumineux, longueur du fondu).
//
// Règle d'or : autour de l'encoche physique, tout reste **noir** pour la cacher. La couleur, le verre et le
// contour n'apparaissent qu'en s'éloignant de l'encoche, sur une distance fixe en points, et s'y fondent.

// MARK: - Modèle

/// Matière de l'île.
enum ThemeMaterial: String, CaseIterable, Identifiable {
    /// Noir opaque, comme l'encoche.
    case matte
    /// Verre dépoli : flou épais de ce qui se trouve derrière l'île.
    case frost
    /// Liquid Glass (natif à partir de macOS 26, imité avant).
    case liquid

    var id: String { rawValue }
    var isGlass: Bool { self != .matte }

    var label: String {
        switch self {
        case .matte: return L("Noir mat", "Matte black")
        case .frost: return L("Verre dépoli", "Frosted glass")
        case .liquid: return "Liquid Glass"
        }
    }
}

/// Épaisseur du verre dépoli : les quatre matières standard d'Apple, de la plus translucide (elle laisse
/// deviner le contexte derrière) à la plus opaque (meilleur contraste pour le texte). « Normale » est celle
/// qu'Apple donne par défaut.
enum FrostThickness: String, CaseIterable, Identifiable {
    case ultraThin, thin, regular, thick

    var id: String { rawValue }

    var label: String {
        switch self {
        case .ultraThin: return L("Ultra-fine", "Ultra-thin")
        case .thin: return L("Fine", "Thin")
        case .regular: return L("Normale", "Regular")
        case .thick: return L("Épaisse", "Thick")
        }
    }

    /// Matière macOS correspondante, en apparence sombre (du flou le plus coloré au plus opaque).
    var material: NSVisualEffectView.Material {
        switch self {
        case .ultraThin: return .hudWindow
        case .thin: return .popover
        case .regular: return .menu
        case .thick: return .sidebar
        }
    }
}

/// Couleur posée sur la matière.
enum ThemeTint: String, CaseIterable, Identifiable {
    case none, ruby, amber, lime, mint, ocean, indigo, orchid, aurora, sunset, graphite, accent, artwork, custom

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: return L("Aucune", "None")
        case .ruby: return L("Rubis", "Ruby")
        case .amber: return L("Ambre", "Amber")
        case .lime: return L("Citron vert", "Lime")
        case .mint: return L("Menthe", "Mint")
        case .ocean: return L("Océan", "Ocean")
        case .indigo: return L("Indigo", "Indigo")
        case .orchid: return L("Orchidée", "Orchid")
        case .aurora: return L("Aurore", "Aurora")
        case .sunset: return L("Crépuscule", "Sunset")
        case .graphite: return L("Graphite", "Graphite")
        case .accent: return L("Accent du système", "System accent")
        case .artwork: return L("Pochette en cours", "Current artwork")
        case .custom: return L("Personnalisée", "Custom")
        }
    }

    /// Tons du dégradé (nil : pas de couleur, ou couleur calculée ailleurs).
    var fixedColors: [NSColor]? {
        let hex: [String]
        switch self {
        case .none, .accent, .artwork, .custom: return nil
        case .ruby: hex = ["#FF4D6D", "#FF8A5B"]
        case .amber: hex = ["#FF9F1C", "#FFD166"]
        case .lime: hex = ["#A3E635", "#2DD4A7"]
        case .mint: hex = ["#2DD4A7", "#38BDF8"]
        case .ocean: hex = ["#2F6BFF", "#19C8D8"]
        case .indigo: hex = ["#4F46E5", "#A855F7"]
        case .orchid: hex = ["#D946EF", "#FB7185"]
        case .aurora: hex = ["#8B5CF6", "#3B82F6", "#22D3EE"]
        case .sunset: hex = ["#FFB347", "#FF5E62", "#8E44EC"]
        case .graphite: hex = ["#7B8794", "#C3CAD4"]
        }
        return hex.compactMap { NSColor(hex: $0) }
    }
}

/// Thème résolu, prêt à dessiner : une simple valeur, indépendante des réglages enregistrés.
struct ThemeStyle: Equatable {
    var material: ThemeMaterial = .matte
    /// Tons du dégradé ; vide : pas de couleur.
    var colors: [NSColor] = []
    /// Force de la couleur (0…1).
    var colorStrength: Double = 0.6
    /// Transparence du verre : 0, dépoli complet (on ne devine que des taches de couleur) ; 1, presque une
    /// vitre nue (on voit net à travers).
    var seeThrough: Double = 0.3
    /// Teinte sombre du verre loin de l'encoche (0 : aucune, 1 : noir). Elle garde le texte blanc lisible.
    var dim: Double = 0.4
    /// Contour lumineux (0 : aucun, 1 : vif avec halo).
    var outline: Double = 0
    /// Fondu vers le noir autour de l'encoche : hauteur sous l'encoche, et largeur de chaque côté (1 : normales).
    var fade: Double = 1
    var fadeWidth: Double = 1
    /// Hauteur, en points depuis le haut de l'écran, sur laquelle le contour lumineux s'efface.
    var outlineFade: Double = 60
    /// Verre rendu dans sa version claire, comme le verre du système quand macOS est en apparence claire.
    var lightGlass = false
    /// Épaisseur du verre dépoli.
    var frostThickness: FrostThickness = .regular

    var isGlass: Bool { material.isGlass }
    var hasColor: Bool { !colors.isEmpty && colorStrength > 0.01 }
    var hasOutline: Bool { outline > 0.01 }
    /// Rien à dessiner d'autre que du noir.
    var isPlain: Bool { !isGlass && !hasColor && !hasOutline }

    /// Dégradé de la couleur.
    var gradient: LinearGradient? {
        guard hasColor else { return nil }
        return LinearGradient(colors: colors.map { Color(nsColor: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Opacité de la couche de couleur : franche sur le noir, plus légère sur le verre pour qu'il reste du
    /// verre (encore plus sur le Liquid Glass, dont il ne faut pas noyer la lentille).
    var fillOpacity: Double {
        switch material {
        case .matte: return colorStrength
        case .frost: return 0.5 * colorStrength
        case .liquid: return 0.35 * colorStrength
        }
    }

    /// Part du voile noir retirée loin de l'encoche pour laisser voir le verre (0 : tout noir, 1 : verre nu).
    var veilCut: Double { isGlass ? 1 - min(max(dim, 0), 1) : 0 }

    /// Opacité de la matière floue. La transparence la fait s'effacer : ce qui est derrière l'île apparaît
    /// alors net à travers elle, au lieu d'être seulement plus ou moins assombri.
    var materialOpacity: Double { 1 - 0.92 * min(max(seeThrough, 0), 1) }

    /// Teinte sombre équivalente à l'ancien réglage unique « transparence » (versions de développement),
    /// qui gardait toujours un peu de voile.
    static func dim(legacyClarity clarity: Double, material: ThemeMaterial) -> Double {
        let ceiling = material == .liquid ? 0.72 : 0.9
        return 1 - ceiling * (1 - pow(1 - min(max(clarity, 0), 1), 1.5))
    }

    /// Dégradé du contour : les tons de la couleur, sinon un reflet blanc.
    var outlineGradient: LinearGradient {
        if hasColor {
            return LinearGradient(colors: colors.map { Color(nsColor: $0) }, startPoint: .leading, endPoint: .trailing)
        }
        return LinearGradient(colors: [.white.opacity(0.95), .white.opacity(0.3), .white.opacity(0.65)],
                              startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Tons d'une couleur de la palette.
    static func colors(for tint: ThemeTint, customHex: String, customHex2: String, artwork: NSColor?) -> [NSColor] {
        switch tint {
        case .none:
            return []
        case .accent:
            let accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .systemBlue
            return [accent, accent.shiftingHue(by: 0.08)]
        case .artwork:
            // Pochette : sa couleur dominante et une voisine, pour garder un dégradé vivant.
            guard let artwork else { return ThemeTint.graphite.fixedColors ?? [] }
            return [artwork, artwork.shiftingHue(by: 0.09)]
        case .custom:
            let first = NSColor(hex: customHex) ?? NSColor(hex: "#9F40F2")!
            return [first, NSColor(hex: customHex2) ?? first]
        default:
            return tint.fixedColors ?? []
        }
    }

    /// Ancien réglage `theme` (jusqu'à la version 1.3) → matière et couleur.
    static func migrate(legacy: String) -> (material: ThemeMaterial, tint: ThemeTint) {
        switch legacy {
        case "frost": return (.frost, .none)
        case "liquid": return (.liquid, .none)
        case "aurora": return (.matte, .aurora)
        case "sunset", "ember": return (.matte, .sunset)
        case "ocean": return (.matte, .ocean)
        case "midnight": return (.matte, .indigo)
        case "mint", "forest": return (.matte, .mint)
        case "lavender", "rose": return (.matte, .orchid)
        case "graphite": return (.matte, .graphite)
        case "artwork": return (.matte, .artwork)
        case "custom": return (.matte, .custom)
        default: return (.matte, .none)
        }
    }
}

/// Thème en cours, partagé par l'île et les fonds (la pochette et l'accent du système changent en direct).
final class ThemeCenter: ObservableObject {
    static let shared = ThemeCenter()

    /// Couleur dominante de la pochette en cours de lecture.
    @Published var artworkAccent: NSColor?

    private var cancellables = Set<AnyCancellable>()

    private init() {
        // Le thème change dès qu'un réglage change, ou la couleur d'accentuation de macOS.
        AppSettings.shared.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSColor.systemColorsDidChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        NSWorkspace.shared.notificationCenter
            .publisher(for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        // Apparence claire / sombre de macOS : le Liquid Glass la suit, comme celui du système.
        DistributedNotificationCenter.default()
            .publisher(for: Notification.Name("AppleInterfaceThemeChangedNotification"))
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    /// macOS est en apparence sombre (réglage global, aussi posé par le mode automatique).
    static var systemIsDark: Bool {
        UserDefaults.standard.string(forKey: "AppleInterfaceStyle")?.lowercased() == "dark"
    }

    /// « Réduire la transparence » (Réglages Système → Accessibilité → Affichage) : comme les matières du
    /// système, le verre devient alors un fond plein.
    static var reduceTransparency: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency }

    /// Thème de l'île.
    var style: ThemeStyle {
        let s = AppSettings.shared
        return ThemeStyle(material: Self.reduceTransparency ? .matte : s.themeMaterial,
                          colors: ThemeStyle.colors(for: s.themeTint, customHex: s.themeCustomHex,
                                                    customHex2: s.themeCustomHex2, artwork: artworkAccent),
                          colorStrength: s.themeIntensity, seeThrough: s.themeGlassSeeThrough, dim: s.themeGlassDim,
                          outline: s.themeOutline, fade: s.themeFade, fadeWidth: s.themeFadeWidth,
                          outlineFade: s.themeOutlineFade, lightGlass: !Self.systemIsDark,
                          frostThickness: s.themeFrostThickness)
    }

    /// Thème des fonds de la barre de menus, ou nil s'ils restent noirs.
    var backdropStyle: ThemeStyle? {
        guard AppSettings.shared.themeBackdrop else { return nil }
        let style = self.style
        return style.isGlass || style.hasColor ? style : nil
    }
}

// MARK: - Masques : fondu au noir

/// Transparent sur l'encoche, opaque loin d'elle : horizontalement en s'écartant de ses bords, verticalement
/// sous `protectedHeight`. Sert de masque à la couleur (ou au verre) pour qu'elle se fonde dans le noir.
///
/// Les fondus sont mesurés **en points depuis l'encoche**, pas en proportion de la vue : une île à peine plus
/// grande que l'encoche (au repos elle dépasse de 1 pt) ne reçoit donc aucune couleur, au lieu d'un liseré
/// coloré écrasé sous l'encoche.
struct AwayFromNotchMask: View {
    /// Largeur de l'encoche (zone centrale qui reste noire).
    let notchWidth: CGFloat
    /// Hauteur en haut de la vue qui reste noire (encoche / barre de menus).
    let protectedHeight: CGFloat
    /// Ajouter la couleur sur les côtés.
    var horizontal = true
    /// Ajouter la couleur sous la hauteur protégée.
    var vertical = true
    /// Marge noire de chaque côté de l'encoche avant que la couleur commence.
    var inset: CGFloat = AwayFromNotchMask.sideInset
    /// Longueur du fondu horizontal ; nil : jusqu'au bord de la vue (fonds sur toute la largeur de l'écran).
    var horizontalFade: CGFloat? = AwayFromNotchMask.islandFade
    /// Échelle de toutes les distances (aperçus miniatures des réglages).
    var scale: CGFloat = 1
    /// Fondu choisi par l'utilisateur : largeur de chaque côté et hauteur sous l'encoche (1 : normales).
    var reachX: CGFloat = 1
    var reachY: CGFloat = 1

    static let sideInset: CGFloat = 12
    static let islandFade: CGFloat = 56
    /// Marge noire sous l'encoche, puis longueur du fondu vertical.
    static let bottomInset: CGFloat = 4
    static let verticalFade: CGFloat = 80

    /// Toile du masque de l'île : fixe et plus grande que l'île, ancrée en haut au centre (voir `notchMask`).
    /// Si le masque suivait la taille de l'île, le halo noir s'étirerait avec elle pendant l'animation.
    static let canvas = CGSize(width: 3000, height: 2400)

    var body: some View {
        if horizontalFade != nil {
            gradients(in: Self.canvas).frame(width: Self.canvas.width, height: Self.canvas.height)
        } else {
            // Fonds immobiles sur toute la largeur de l'écran : le fondu va jusqu'au bord de la vue.
            GeometryReader { geo in gradients(in: geo.size) }
        }
    }

    private func gradients(in size: CGSize) -> some View {
        let half = size.width / 2
        let start = notchWidth / 2 + inset * scale
        let sides = horizontal
            ? Self.ramp(start: start, fade: horizontalFade.map { $0 * scale * reachX } ?? max(half - start, 1), length: half) : []
        let below = vertical
            ? Self.ramp(start: protectedHeight + Self.bottomInset * scale, fade: Self.verticalFade * scale * reachY,
                        length: size.height) : []
        // La rampe part du centre : on la déroule vers la droite et son miroir vers la gauche.
        let right = sides.map { Gradient.Stop(color: .white.opacity($0.alpha), location: 0.5 + $0.position / 2) }
        let left = sides.reversed().map { Gradient.Stop(color: .white.opacity($0.alpha), location: 0.5 - $0.position / 2) }
        return ZStack {
            if !sides.isEmpty {
                LinearGradient(stops: left + right, startPoint: .leading, endPoint: .trailing)
            }
            if !below.isEmpty {
                LinearGradient(stops: below.map { .init(color: .white.opacity($0.alpha), location: $0.position) },
                               startPoint: .top, endPoint: .bottom)
            }
        }
    }

    /// Part de couleur (0…1) en un point repéré depuis l'encoche : `dx` pt à côté de son bord, `dy` pt dessous.
    static func coverage(dx: CGFloat, dy: CGFloat, inset: CGFloat = sideInset,
                         reachX: CGFloat = 1, reachY: CGFloat = 1) -> Double {
        func smooth(_ t: CGFloat) -> Double { let c = Double(min(max(t, 0), 1)); return c * c * (3 - 2 * c) }
        let h = smooth((dx - inset) / (islandFade * reachX)), v = smooth((dy - bottomInset) / (verticalFade * reachY))
        return 1 - (1 - h) * (1 - v)
    }

    /// Rampe adoucie de 0 (à `start` pt) vers 1 (à `start + fade` pt) le long d'un axe de `length` pt.
    /// Positions rendues en fraction de `length`. Vide si la couleur n'a pas la place de commencer.
    static func ramp(start: CGFloat, fade: CGFloat, length: CGFloat) -> [(position: CGFloat, alpha: Double)] {
        guard length > 0, fade > 0, start < length else { return [] }
        let from = max(start, 0)
        let to = min(start + fade, length)
        var stops: [(position: CGFloat, alpha: Double)] = from > 0 ? [(0, 0)] : []
        let steps = 8
        for i in 0...steps {
            let x = from + (to - from) * CGFloat(i) / CGFloat(steps)
            let t = Double(min(max((x - start) / fade, 0), 1))
            stops.append((x / length, t * t * (3 - 2 * t)))
        }
        if to < length { stops.append((1, 1)) }
        return stops
    }
}

/// Transparent tout en haut de l'écran, opaque `length` pt plus bas : les contours s'y fondent au lieu de
/// s'arrêter net contre le bord de l'écran.
struct TopEdgeFade: View {
    /// Hauteur du fondu, en points.
    var length: CGFloat = 60

    var body: some View {
        let canvas = AwayFromNotchMask.canvas
        let stops = AwayFromNotchMask.ramp(start: 0, fade: max(length, 0.5), length: canvas.height)
        LinearGradient(stops: stops.map { .init(color: .white.opacity($0.alpha), location: $0.position) },
                       startPoint: .top, endPoint: .bottom)
            .frame(width: canvas.width, height: canvas.height)
    }
}

extension View {
    /// Masque « loin de l'encoche », ancré en haut au centre de la vue.
    func notchMask(_ mask: AwayFromNotchMask) -> some View {
        self.mask(alignment: .top) { mask }
    }

    /// Fond le haut de la vue dans le bord supérieur de l'écran.
    func topEdgeFade(length: CGFloat) -> some View {
        self.mask(alignment: .top) { TopEdgeFade(length: length) }
    }
}

// MARK: - Formes

/// Forme qui sait donner son contour sans le bord collé au haut de l'écran, pour les contours lumineux.
protocol ThemeShape: Shape {
    associatedtype Outline: Shape
    var outline: Outline { get }
}

/// Prolonge une forme au-dessus de son bord supérieur : l'arête du verre sort ainsi de l'écran.
struct RaisedTop<S: Shape>: Shape {
    var shape: S
    var extra: CGFloat = 12

    var animatableData: S.AnimatableData {
        get { shape.animatableData }
        set { shape.animatableData = newValue }
    }

    func path(in rect: CGRect) -> Path {
        // Fusion en un seul contour (1 pt de recouvrement) : deux tracés accolés laisseraient au verre une
        // arête, donc un reflet, le long de leur jointure.
        var path = shape.path(in: rect)
        if #available(macOS 14, *) {
            return path.union(Path(CGRect(x: rect.minX, y: rect.minY - extra, width: rect.width, height: extra + 1)))
        }
        path.addRect(CGRect(x: rect.minX, y: rect.minY - extra, width: rect.width, height: extra))
        return path
    }
}

/// Rectangle aux seuls coins inférieurs arrondis (compatible macOS 13).
struct UnevenRoundedRect: Shape {
    var bottomRadius: CGFloat
    func path(in rect: CGRect) -> Path {
        let r = min(bottomRadius, rect.height / 2, rect.width / 2)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r), control: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

// MARK: - Verre

private struct ThemeInWindowKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// Vrai dans les aperçus des réglages : le verre y floute ou déforme le contenu de la fenêtre placé
    /// dessous (le faux fond d'écran de l'aperçu) au lieu de ce qui se trouve derrière la fenêtre. Ce sont
    /// les vraies matières, pas une imitation.
    var themeInWindow: Bool {
        get { self[ThemeInWindowKey.self] }
        set { self[ThemeInWindowKey.self] = newValue }
    }
}

/// Matière floue standard de macOS, toujours en apparence sombre (le contenu de l'île est blanc).
struct FrostMaterial: View {
    var material: NSVisualEffectView.Material = FrostThickness.regular.material
    @Environment(\.themeInWindow) private var inWindow

    var body: some View {
        VisualEffectBlur(material: material, blendingMode: inWindow ? .withinWindow : .behindWindow)
    }
}

/// Vue AppKit transparente aux clics.
final class PassthroughView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Lentille de verre native de macOS 26 : nette au centre, elle déforme l'image sur ses bords et porte un
/// reflet sur son arête — le vrai Liquid Glass, là où `glassEffect(.clear)` ne donne qu'un flou.
///
/// C'est une variante interne de `NSGlassEffectView` (réglage `_variant`, tracé libre par `_setPath:`), que
/// l'API publique n'expose pas. Si une future version de macOS ne les propose plus, `isAvailable` devient
/// faux et l'île revient au verre public.
enum LensGlass {
    /// Variante « lentille » : image nette, réfraction sur les bords.
    static let variant = 11
    /// Toile fixe de la vue AppKit, ancrée en haut au centre de l'île et qui déborde un peu au-dessus.
    static let canvas = CGSize(width: 1600, height: 1400)
    static let topPad: CGFloat = 24

    static let isAvailable: Bool = {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            return NSGlassEffectView.instancesRespond(to: NSSelectorFromString("set_variant:"))
                && NSGlassEffectView.instancesRespond(to: NSSelectorFromString("_setPath:"))
        }
        #endif
        return false
    }()
}

#if compiler(>=6.2)
/// La lentille, à la forme de l'île. Vue animable : SwiftUI la redessine à chaque image de l'animation avec
/// la forme et la taille interpolées, et seul le **tracé** du verre change — la vue AppKit, elle, ne bouge
/// jamais (toile fixe), ce qui la garde synchrone avec le reste de l'île, rebond compris.
@available(macOS 26.0, *)
struct LensGlassShape<S: Shape>: View, Animatable {
    var shape: S
    var size: CGSize

    var animatableData: AnimatablePair<S.AnimatableData, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(shape.animatableData, AnimatablePair(size.width, size.height)) }
        set {
            shape.animatableData = newValue.first
            size = CGSize(width: newValue.second.first, height: newValue.second.second)
        }
    }

    var body: some View {
        let canvas = LensGlass.canvas
        let rect = CGRect(x: (canvas.width - size.width) / 2, y: LensGlass.topPad, width: size.width, height: size.height)
        LensGlassView(path: RaisedTop(shape: shape, extra: LensGlass.topPad + 8).path(in: rect).cgPath)
            .frame(width: canvas.width, height: canvas.height)
            .offset(y: -LensGlass.topPad)
    }
}

@available(macOS 26.0, *)
struct LensGlassView: NSViewRepresentable {
    /// Tracé en coordonnées SwiftUI (y vers le bas) dans la toile.
    let path: CGPath

    func makeNSView(context: Context) -> PassthroughView {
        let container = PassthroughView()
        let glass = NSGlassEffectView(frame: container.bounds)
        glass.autoresizingMask = [.width, .height]
        glass.setValue(LensGlass.variant, forKey: "_variant")
        container.addSubview(glass)
        return container
    }

    func updateNSView(_ container: PassthroughView, context: Context) {
        guard let glass = container.subviews.first else { return }
        // AppKit compte les y depuis le bas : on retourne le tracé dans la hauteur de la toile.
        var flip = CGAffineTransform(translationX: 0, y: LensGlass.canvas.height).scaledBy(x: 1, y: -1)
        guard let flipped = path.copy(using: &flip) else { return }
        let selector = NSSelectorFromString("_setPath:")
        typealias Setter = @convention(c) (AnyObject, Selector, CGPath) -> Void
        unsafeBitCast(glass.method(for: selector), to: Setter.self)(glass, selector, flipped)
    }
}
#endif

/// Plaque de verre à la forme de l'île : dépoli (matière standard d'Apple) ou Liquid Glass.
struct GlassSurface<S: Shape>: View {
    let shape: S
    let liquid: Bool
    /// Part de flou : 1, matière floue entière ; vers 0, on voit net à travers.
    var haze: Double = 1
    /// Présence du verre (0 : île toute noire).
    var presence: Double = 1
    /// Liquid Glass dans sa version claire.
    var light = false
    /// Épaisseur du verre dépoli.
    var thickness: FrostThickness = .regular
    /// Taille de l'île, nécessaire à la lentille native (absente : verre public).
    var size: CGSize? = nil

    var body: some View {
        if liquid {
            liquidGlass
        } else {
            FrostMaterial(material: thickness.material).clipShape(shape).opacity(haze * presence)
        }
    }

    @ViewBuilder
    private var liquidGlass: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            if let size, LensGlass.isAvailable {
                // La lentille fait le verre ; par-dessus, un peu du verre public flou selon la transparence
                // choisie, sans jamais la masquer complètement : un Liquid Glass reste une lentille.
                Color.clear
                    .overlay(alignment: .top) { LensGlassShape(shape: shape, size: size).opacity(presence) }
                    .overlay { publicGlass.opacity(0.35 * haze * presence) }
            } else {
                publicGlass.opacity(haze * presence)
            }
        } else {
            imitation.opacity(haze * presence)
        }
        #else
        imitation.opacity(haze * presence)
        #endif
    }

    #if compiler(>=6.2)
    /// Verre de l'API publique : flou coloré, avec un peu de réfraction sur l'arête.
    @available(macOS 26.0, *)
    private var publicGlass: some View {
        Color.clear.glassEffect(.clear, in: RaisedTop(shape: shape))
            .environment(\.colorScheme, light ? .light : .dark)
    }
    #endif

    /// Avant macOS 26 : flou plus fin et reflet en haut, pour rester distinct du verre dépoli.
    private var imitation: some View {
        FrostMaterial(material: .fullScreenUI)
            .overlay(LinearGradient(colors: [.white.opacity(0.16), .clear], startPoint: .top, endPoint: .center))
            .clipShape(shape)
    }
}

// MARK: - Dessin de l'île et des fonds

/// Forme noire de l'île habillée par le thème. Sur l'encoche elle reste toujours noire et opaque ; en
/// s'éloignant, le noir se teinte ou s'éclaircit pour laisser voir le verre dessous.
struct ThemedShape<S: ThemeShape>: View {
    let shape: S
    let style: ThemeStyle
    let notchWidth: CGFloat
    let protectedHeight: CGFloat
    /// Rayon des oreilles de la forme : la couleur ne commence qu'au-delà.
    var earRadius: CGFloat = 0
    var shadowOpacity: Double = 0
    /// Taille de l'île, quand l'appelant l'anime lui-même : elle permet la lentille native du Liquid Glass.
    var size: CGSize? = nil
    /// Échelle des distances (aperçus miniatures des réglages).
    var scale: CGFloat = 1
    /// Présence du thème : 1, dessiné ; 0, île toute noire. Toutes les couches restent en place et seule
    /// leur opacité change, pour que la forme continue de se déformer d'un seul tenant pendant l'animation
    /// (changer de couches ferait un fondu entre deux îles).
    var presence: Double = 1

    var body: some View {
        let away = AwayFromNotchMask(notchWidth: notchWidth, protectedHeight: protectedHeight,
                                     inset: max(AwayFromNotchMask.sideInset, earRadius / max(scale, 0.01) + 4),
                                     scale: scale, reachX: CGFloat(style.fadeWidth), reachY: CGFloat(style.fade))
        let outlineFade = CGFloat(style.outlineFade) * scale
        ZStack {
            if style.isGlass {
                // Pas d'ombre portée ici : une forme noire sous le verre dépasserait de lui pendant le rebond.
                if style.material == .frost {
                    // Ombre douce d'une matière flottante, tracée sous le verre le long de son contour (un
                    // aplat noir dépasserait du verre pendant le rebond).
                    shape.outline.stroke(Color.black.opacity(0.35), lineWidth: 4 * scale)
                        .blur(radius: 8 * scale)
                        .offset(y: 3 * scale)
                        .opacity(shadowOpacity * 1.4 * presence)
                }
                GlassSurface(shape: shape, liquid: style.material == .liquid, haze: style.materialOpacity,
                             presence: presence, light: style.lightGlass, thickness: style.frostThickness, size: size)
                // Voile noir : opaque sur l'encoche, percé en s'en éloignant.
                shape.fill(Color.black)
                    .overlay { Color.black.opacity(style.veilCut * presence).notchMask(away).blendMode(.destinationOut) }
                    .compositingGroup()
            } else {
                shape.fill(Color.black)
                    .shadow(color: .black.opacity(shadowOpacity), radius: 18, y: 8)
            }
            if style.material == .frost {
                // Filet clair des matières d'Apple : un trait très fin qui détache le verre de ce qu'il recouvre.
                shape.outline.stroke(Color.white.opacity(0.18), lineWidth: 0.5)
                    .notchMask(away)
                    .topEdgeFade(length: max(outlineFade, 12 * scale))
                    .opacity(presence)
            }
            // Couleur : par-dessus le voile pour rester vive, mais jamais sur l'encoche.
            if let gradient = style.gradient {
                gradient.opacity(style.fillOpacity * presence).notchMask(away).clipShape(shape)
            }
            if style.hasOutline {
                let gradient = style.outlineGradient
                // Halo diffus, seulement quand le contour est poussé.
                if style.outline > 0.4 {
                    shape.outline.stroke(gradient, lineWidth: 3 * scale)
                        .blur(radius: 5 * scale)
                        .opacity((style.outline - 0.4) * 1.1 * presence)
                        .notchMask(away)
                        .topEdgeFade(length: outlineFade)
                }
                // Trait : contour ouvert (rien le long du haut de l'écran), fondu vers le haut et vers l'encoche.
                shape.outline.stroke(gradient, lineWidth: (1 + 0.5 * style.outline) * max(scale, 0.6))
                    .opacity(min(1, 0.3 + style.outline) * presence)
                    .notchMask(away)
                    .topEdgeFade(length: outlineFade)
            }
        }
        .allowsHitTesting(false)
    }
}

extension View {
    /// Habille un fond noir (barre, dégradé, bord d'écran) avec le thème, seulement loin de l'encoche et là
    /// où ce fond est opaque. Les fonds couvrent toute la largeur de l'écran : la couleur ne vient que des
    /// côtés, pour que rien de coloré n'apparaisse sous l'encoche.
    func themeTint(_ theme: ThemeCenter, notchWidth: CGFloat, protectedHeight: CGFloat) -> some View {
        let style = theme.backdropStyle
        let away = AwayFromNotchMask(notchWidth: notchWidth, protectedHeight: protectedHeight,
                                     vertical: false, horizontalFade: nil)
        return ZStack {
            if let style, style.isGlass {
                FrostMaterial(material: style.frostThickness.material).opacity(style.materialOpacity).mask(self)
                overlay { Color.black.opacity(style.veilCut).notchMask(away).blendMode(.destinationOut) }
                    .compositingGroup()
            } else {
                self
            }
            if let gradient = style?.gradient, let style {
                gradient.opacity(style.fillOpacity).notchMask(away).mask(self).allowsHitTesting(false)
            }
        }
    }
}

// MARK: - Couleurs en hexadécimal

extension NSColor {
    convenience init?(hex: String) {
        var text = hex.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        self.init(srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
                  green: CGFloat((value >> 8) & 0xFF) / 255,
                  blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }

    /// Même couleur, teinte décalée sur le cercle chromatique (0…1).
    func shiftingHue(by amount: CGFloat) -> NSColor {
        guard let rgb = usingColorSpace(.sRGB) else { return self }
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        rgb.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return NSColor(hue: (h + amount + 1).truncatingRemainder(dividingBy: 1), saturation: s, brightness: b, alpha: a)
    }

    var hexString: String {
        guard let rgb = usingColorSpace(.sRGB) else { return "#9F40F2" }
        return String(format: "#%02X%02X%02X",
                      Int((rgb.redComponent * 255).rounded()),
                      Int((rgb.greenComponent * 255).rounded()),
                      Int((rgb.blueComponent * 255).rounded()))
    }
}
