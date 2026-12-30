import SwiftUI
import UniformTypeIdentifiers

// MARK: - Forme de l'encoche

/// Rectangle aux coins inférieurs arrondis, avec deux "oreilles" concaves en haut
/// (comme l'encoche physique) pour se fondre dans la barre de menus.
struct NotchShape: ThemeShape {
    var topRadius: CGFloat
    var bottomRadius: CGFloat
    /// Contour ouvert : sans le bord du haut, collé au bord de l'écran, qui ne doit jamais être tracé.
    var open = false

    var outline: NotchShape { NotchShape(topRadius: topRadius, bottomRadius: bottomRadius, open: true) }

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topRadius, bottomRadius) }
        set { topRadius = newValue.first; bottomRadius = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        let t = min(topRadius, rect.width / 4)
        let b = min(bottomRadius, (rect.height - t) / 2, (rect.width - 2 * t) / 2)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.minX + t, y: rect.minY + t),
                       control: CGPoint(x: rect.minX + t, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX + t, y: rect.maxY - b))
        p.addQuadCurve(to: CGPoint(x: rect.minX + t + b, y: rect.maxY),
                       control: CGPoint(x: rect.minX + t, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - t - b, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - t, y: rect.maxY - b),
                       control: CGPoint(x: rect.maxX - t, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - t, y: rect.minY + t))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY),
                       control: CGPoint(x: rect.maxX - t, y: rect.minY))
        if !open { p.closeSubpath() }
        return p
    }
}

// MARK: - Vue racine

struct IslandView: View {
    @ObservedObject var model: IslandModel
    @ObservedObject var media: MediaMonitor
    @ObservedObject var privacy: PrivacyMonitor
    @ObservedObject var battery: BatteryMonitor
    @ObservedObject var timer: TimerModel
    @ObservedObject var settings: AppSettings
    @ObservedObject private var theme = ThemeCenter.shared

    // Ressort proche de celui de la Dynamic Island de l'iPhone
    private let spring = Animation.spring(response: 0.42, dampingFraction: 0.74)
    /// Repli : ressort sans dépassement, pour que l'île ne passe jamais sous la taille de l'encoche physique.
    private let settle = Animation.spring(response: 0.36, dampingFraction: 1.0)

    var body: some View {
        let state = model.state
        let nominal = model.size(for: state)
        // Chaque frappe dans la barre de recherche gonfle l'île un instant : seule la forme bouge, pas son contenu.
        let bump = state == .expanded ? model.search.bump : 0
        let size = CGSize(width: nominal.width + 10 * bump, height: nominal.height + 5 * bump)
        let shape = NotchShape(topRadius: model.earRadius, bottomRadius: bottomRadius(for: state))
        // Sur un écran sans encoche, l'île au repos est invisible (pas de fausse encoche).
        let hidden = state == .collapsed && !model.geometry.hasNotch && !model.isHovering
        let tucked = model.isTuckedAway

        ZStack(alignment: .top) {
            // Pilule principale
            ZStack(alignment: .top) {
                // Noir sur l'encoche ; couleur ou verre du thème seulement en s'en éloignant.
                // Option « noire quand elle est repliée » : le thème ne paraît qu'une fois l'île ouverte.
                ThemedShape(shape: shape, style: theme.style, notchWidth: model.geometry.notchWidth,
                            protectedHeight: model.geometry.notchHeight, earRadius: model.earRadius,
                            shadowOpacity: state == .expanded ? 0.5 : 0, size: size,
                            presence: settings.themeExpandedOnly && state != .expanded ? 0 : 1)

                // Le rognage est porté par un conteneur stable et non par chaque contenu : un contenu qui
                // apparaît ou disparaît garderait sinon son propre rognage figé (taille d'arrivée ou de départ)
                // et son texte déborderait de l'île pendant qu'elle se déforme.
                ZStack(alignment: .top) { content(for: state) }
                    .frame(width: size.width, height: size.height, alignment: .top)
                    .clipShape(shape)
            }
            .frame(width: size.width, height: size.height)
            .contentShape(shape)
            // Clic court : ouvre l'app de l'activité. Appui long : déploie l'île.
            .modifier(PillGestures(enabled: state != .expanded,
                                   tap: { model.tapPill() },
                                   longPress: { model.expand() }))
            // Fichiers déposés sur l'île → étagère
            .onDrop(of: [UTType.fileURL],
                    isTargeted: Binding(get: { model.shelf.isTargeted },
                                        set: { model.shelf.isTargeted = $0 })) { providers in
                guard settings.showShelf else { return false }
                return model.shelf.handleDrop(providers)
            }

            // Bulle de la seconde activité, comme sur iPhone
            if model.showsBubble, let activity = model.secondaryActivity {
                BubbleView(activity: activity, model: model, media: media, privacy: privacy, timer: timer)
                    .frame(width: model.bubbleDiameter, height: model.bubbleDiameter)
                    .contentShape(Circle())
                    .onTapGesture { model.tapBubble() }
                    .offset(x: model.bubbleOffset, y: 1)
                    .transition(.scale(scale: 0.2).combined(with: .opacity))
            }
        }
        .opacity(hidden || tucked ? 0 : 1)
        // Écran sans encoche : l'île glisse hors de l'écran par le haut tant qu'on ne vient pas la chercher.
        .offset(y: tucked ? -size.height : 0)
        .animation(.easeOut(duration: 0.22), value: tucked)
        // Léger rebond seulement à l'ouverture ; aucun dépassement en se repliant.
        .animation(state == .expanded ? spring : settle, value: state)
        .animation(settle, value: model.secondaryActivity)
        .animation(settle, value: model.primaryActivity)
        .animation(.easeInOut(duration: 0.2), value: hidden)
        // Recherche : l'île épouse le nombre de résultats, et bat à chaque frappe.
        .animation(spring, value: model.searchMode)
        .animation(.spring(response: 0.34, dampingFraction: 0.72), value: model.search.results.count)
        .animation(.spring(response: 0.24, dampingFraction: 0.5), value: model.search.bump)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // Collée au bord de l'écran : on ignore la zone de l'encoche que macOS réserve en haut.
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
    }

    /// Apparition et disparition du panneau étendu.
    static var expandedTransition: AnyTransition {
        .opacity.combined(with: .scale(scale: 0.96, anchor: .top))
    }

    private func bottomRadius(for state: IslandState) -> CGFloat {
        switch state {
        case .collapsed: return 9
        case .idle: return 11
        case .compact: return 11
        case .expanded: return 34
        }
    }

    /// Chaque contenu garde la taille de son propre état, même pendant qu'il s'efface : c'est la forme de
    /// l'île, en se déformant, qui le découvre ou le recouvre.
    @ViewBuilder
    private func content(for state: IslandState) -> some View {
        let own = model.size(for: state)
        switch state {
        case .collapsed:
            Color.clear
        case .idle:
            IdleContent(model: model, battery: battery, settings: settings)
                .overlay(alignment: .trailing) { PrivacyDots(model: model, privacy: privacy).padding(.trailing, 5) }
                .padding(.horizontal, model.earRadius)
                .frame(width: own.width, height: own.height, alignment: .top)
                .transition(.opacity)
        case .compact:
            CompactContent(model: model, media: media, privacy: privacy, battery: battery, timer: timer)
                .overlay(alignment: .trailing) { PrivacyDots(model: model, privacy: privacy).padding(.trailing, 5) }
                .padding(.horizontal, model.earRadius)
                .frame(width: own.width, height: own.height, alignment: .top)
                .transition(.opacity)
        case .expanded:
            ExpandedContent(model: model, media: media, privacy: privacy, battery: battery,
                            timer: timer, settings: settings)
                .padding(.horizontal, model.earRadius)
                .frame(width: own.width, height: own.height, alignment: .top)
                .transition(Self.expandedTransition)
        }
    }
}

/// Gestes de la pilule, désactivés une fois déployée pour ne pas gêner les boutons.
/// Important : la vue reste la même (pas de `if`), sinon SwiftUI remplace la pilule par une autre
/// pendant l'animation au lieu de la déformer, ce qui crée un décalage visible.
struct PillGestures: ViewModifier {
    let enabled: Bool
    let tap: () -> Void
    let longPress: () -> Void

    func body(content: Content) -> some View {
        let mask: GestureMask = enabled ? .all : .subviews
        return content
            .gesture(LongPressGesture(minimumDuration: 0.35).onEnded { _ in longPress() }, including: mask)
            .simultaneousGesture(TapGesture().onEnded { tap() }, including: mask)
    }
}

