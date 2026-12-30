import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Barre de recherche

/// Barre compacte du panneau étendu. Tant qu'elle n'a pas le curseur, c'est un simple bouton :
/// la fenêtre de l'île ne prend le clavier qu'au moment où l'on s'en sert.
struct SearchBar: View {
    @ObservedObject var model: IslandModel
    @ObservedObject var search: SearchModel

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(search.isActive ? 0.9 : 0.5))
                // La loupe bat avec la frappe, comme l'île.
                .scaleEffect(1 + 0.18 * search.bump)
            ZStack(alignment: .leading) {
                if search.query.isEmpty {
                    Text(L("Rechercher une app ou un fichier", "Search for an app or a file"))
                        .font(.system(size: 12.5))
                        .foregroundStyle(.white.opacity(0.4))
                        .lineLimit(1)
                        .transition(.opacity)
                }
                SearchTextField(search: search)
                    .allowsHitTesting(search.isActive)
            }
            if !search.query.isEmpty {
                Button { search.query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .buttonStyle(.plain)
                .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Capsule().fill(Color.white.opacity(search.isActive ? 0.13 : 0.07)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(search.isActive ? 0.16 : 0), lineWidth: 0.5))
        .contentShape(Capsule())
        .onTapGesture { model.beginSearch() }
        .modifier(ShakeEffect(shakes: CGFloat(search.shake)))
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: search.isActive)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: search.query.isEmpty)
        .animation(.linear(duration: 0.36), value: search.shake)
    }
}

/// Refus : la barre oscille de gauche à droite puis revient, comme le champ du mot de passe de macOS.
struct ShakeEffect: GeometryEffect {
    var shakes: CGFloat
    var animatableData: CGFloat {
        get { shakes }
        set { shakes = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        // Entre deux valeurs entières : trois allers-retours qui s'amortissent.
        let progress = shakes - shakes.rounded(.down)
        let offset = 7 * sin(progress * .pi * 6) * (1 - progress)
        return ProjectionTransform(CGAffineTransform(translationX: offset, y: 0))
    }
}

// MARK: - Résultats

struct SearchResultsList: View {
    @ObservedObject var search: SearchModel
    @Namespace private var highlight

    var body: some View {
        VStack(spacing: 0) {
            if search.results.isEmpty {
                Text(L("Aucun résultat", "No results"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.4))
                    .frame(maxWidth: .infinity)
                    .frame(height: IslandModel.searchEmptyHeight)
                    .transition(.opacity)
            }
            ForEach(Array(search.results.enumerated()), id: \.element.id) { position, result in
                let selected = position == search.selection
                SearchResultRow(result: result, selected: selected,
                                launching: search.launching == result.id,
                                dimmed: search.launching != nil && search.launching != result.id)
                    .frame(height: IslandModel.searchRowHeight)
                    .background {
                        if selected {
                            // Une seule surbrillance, qui glisse d'une ligne à l'autre.
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.white.opacity(0.12))
                                .matchedGeometryEffect(id: "selection", in: highlight)
                        }
                    }
                    .contentShape(Rectangle())
                    .onHover { inside in if inside { search.selection = position } }
                    .onTapGesture { search.activate(result) }
                    .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .top)))
            }
        }
        .animation(.spring(response: 0.26, dampingFraction: 0.82), value: search.selection)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: search.launching)
    }
}

struct SearchResultRow: View {
    let result: SearchResult
    let selected: Bool
    let launching: Bool
    let dimmed: Bool

    var body: some View {
        HStack(spacing: 9) {
            Image(nsImage: SearchIcons.icon(for: result))
                .resizable()
                .interpolation(.high)
                .frame(width: 24, height: 24)
                // À l'ouverture, l'icône grossit comme si elle sautait vers l'encoche.
                .scaleEffect(launching ? 1.35 : 1)
            VStack(alignment: .leading, spacing: 0) {
                Text(result.name)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(result.detail)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
                    .truncationMode(.head)
            }
            Spacer(minLength: 6)
            Image(systemName: "return")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.45))
                .opacity(selected ? 1 : 0)
        }
        .padding(.horizontal, 8)
        .opacity(dimmed ? 0.3 : 1)
    }
}

/// Icônes des résultats. Pour un fichier, l'icône de son type suffit : on ne touche pas au fichier,
/// donc aucune demande d'accès aux dossiers Documents ou Téléchargements.
@MainActor
enum SearchIcons {
    private static var cache: [String: NSImage] = [:]

    static func icon(for result: SearchResult) -> NSImage {
        let key: String
        switch result.kind {
        case .app: key = result.url.path
        case .folder: key = "public.folder"
        case .file: key = "." + result.url.pathExtension.lowercased()
        }
        if let cached = cache[key] { return cached }
        let image: NSImage
        switch result.kind {
        case .app: image = NSWorkspace.shared.icon(forFile: result.url.path)
        case .folder: image = NSWorkspace.shared.icon(for: .folder)
        case .file: image = NSWorkspace.shared.icon(for: UTType(filenameExtension: result.url.pathExtension) ?? .data)
        }
        cache[key] = image
        return image
    }
}

// MARK: - Champ de saisie

/// Champ AppKit : flèches, Retour et Échap sont interceptés (impossible en SwiftUI avant macOS 14).
struct SearchTextField: NSViewRepresentable {
    @ObservedObject var search: SearchModel

    func makeCoordinator() -> Coordinator { Coordinator(search: search) }

    func makeNSView(context: Context) -> SearchNSTextField {
        let field = SearchNSTextField()
        field.delegate = context.coordinator
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 12.5)
        field.textColor = .white
        field.appearance = NSAppearance(named: .darkAqua)
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.cell?.usesSingleLineMode = true
        let search = search
        field.wantsFocus = { search.isActive }
        return field
    }

    func updateNSView(_ field: SearchNSTextField, context: Context) {
        if field.stringValue != search.query { field.stringValue = search.query }
        let active = search.isActive
        // Hors de la mise à jour de la vue : changer le premier répondeur ici même est interdit.
        DispatchQueue.main.async {
            guard let window = field.window else { return }
            let editing = field.currentEditor() != nil
            if active, !editing {
                window.makeFirstResponder(field)
            } else if !active, editing {
                window.makeFirstResponder(nil)
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        let search: SearchModel
        init(search: SearchModel) { self.search = search }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            search.query = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.moveDown(_:)), #selector(NSResponder.insertTab(_:)):
                search.move(by: 1)
            case #selector(NSResponder.moveUp(_:)), #selector(NSResponder.insertBacktab(_:)):
                search.move(by: -1)
            case #selector(NSResponder.insertNewline(_:)):
                search.activateSelection()
            case #selector(NSResponder.cancelOperation(_:)):
                search.cancel()
            default:
                return false
            }
            return true
        }
    }
}

final class SearchNSTextField: NSTextField {
    /// La recherche est en cours : le champ doit avoir le curseur dès que la fenêtre reçoit le clavier.
    var wantsFocus: () -> Bool = { false }
    private var keyObserver: NSObjectProtocol?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let keyObserver { NotificationCenter.default.removeObserver(keyObserver) }
        keyObserver = nil
        guard let window else { return }
        // La fenêtre de l'île ne peut prendre le clavier qu'une fois la recherche lancée : c'est à ce
        // moment-là, et pas avant, que le champ peut devenir premier répondeur.
        keyObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.wantsFocus(), self.currentEditor() == nil else { return }
                self.window?.makeFirstResponder(self)
            }
        }
    }

    deinit {
        if let keyObserver { NotificationCenter.default.removeObserver(keyObserver) }
    }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        (currentEditor() as? NSTextView)?.insertionPointColor = .white
        return accepted
    }

    /// L'app n'a pas de menu Édition : ⌘A, ⌘C, ⌘V, ⌘X et ⌘Z sont relayés à la main.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard currentEditor() != nil,
              event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
              let key = event.charactersIgnoringModifiers else { return super.performKeyEquivalent(with: event) }
        let action: Selector
        switch key {
        case "a": action = #selector(NSText.selectAll(_:))
        case "c": action = #selector(NSText.copy(_:))
        case "v": action = #selector(NSText.paste(_:))
        case "x": action = #selector(NSText.cut(_:))
        case "z": action = Selector(("undo:"))
        default: return super.performKeyEquivalent(with: event)
        }
        return NSApp.sendAction(action, to: nil, from: self)
    }
}
