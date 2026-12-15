import SwiftUI
import AppKit

// Réglages du thème : aperçu en direct, choix de la matière et de la couleur, curseurs.

/// « Fond d'écran » des aperçus : des couleurs vives et des formes nettes, pour que l'on voie le verre
/// dépoli les flouter et le Liquid Glass les déformer sur ses bords.
struct PreviewWallpaper: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                LinearGradient(colors: [Color(red: 0.13, green: 0.30, blue: 0.82), Color(red: 0.50, green: 0.33, blue: 0.84),
                                        Color(red: 0.95, green: 0.50, blue: 0.52)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(Color(red: 0.22, green: 0.86, blue: 0.96)).frame(width: h * 0.62).position(x: w * 0.30, y: h * 0.30)
                Circle().fill(Color(red: 1.0, green: 0.80, blue: 0.30)).frame(width: h * 0.50).position(x: w * 0.68, y: h * 0.60)
                Circle().stroke(Color.white.opacity(0.9), lineWidth: max(2, h * 0.03))
                    .frame(width: h * 0.42).position(x: w * 0.56, y: h * 0.22)
                RoundedRectangle(cornerRadius: h * 0.05).fill(Color(red: 0.98, green: 0.30, blue: 0.48))
                    .frame(width: h * 0.42, height: h * 0.24).rotationEffect(.degrees(-14)).position(x: w * 0.42, y: h * 0.68)
                // Bandes fines : le repère le plus parlant pour le flou et la réfraction.
                ForEach(0..<7, id: \.self) { i in
                    Capsule().fill(Color.white.opacity(0.75))
                        .frame(width: h * 0.34, height: max(1.5, h * 0.022))
                        .position(x: w * 0.5 + (CGFloat(i) - 3) * h * 0.012, y: h * (0.36 + CGFloat(i) * 0.075))
                }
            }
        }
        .clipped()
    }
}

/// Aperçu en direct : fond d'écran, fond de la barre de menus selon le style choisi, encoche et île ouverte.
/// Le verre y est le vrai (matière floue ou lentille native), appliqué au faux fond d'écran.
struct ThemePreview: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var theme = ThemeCenter.shared

    private let height: CGFloat = 160
    private let notch: CGFloat = 84
    private let bar: CGFloat = 18
    private let island = CGSize(width: 230, height: 112)

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .top) {
                PreviewWallpaper()
                backdrop(width: w)
                // Île ouverte, avec un contenu factice pour juger de la lisibilité
                ZStack(alignment: .top) {
                    ThemedShape(shape: NotchShape(topRadius: 5, bottomRadius: 24), style: theme.style,
                                notchWidth: notch, protectedHeight: bar, earRadius: 5, shadowOpacity: 0.5,
                                size: island, scale: 0.5)
                    HStack(spacing: 9) {
                        RoundedRectangle(cornerRadius: 7).fill(.white.opacity(0.24)).frame(width: 32, height: 32)
                        VStack(alignment: .leading, spacing: 6) {
                            Capsule().fill(.white.opacity(0.92)).frame(width: 78, height: 6)
                            Capsule().fill(.white.opacity(0.55)).frame(width: 50, height: 5)
                        }
                        Spacer()
                        Image(systemName: "play.fill").font(.system(size: 13)).foregroundStyle(.white.opacity(0.92))
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, bar + 38)
                }
                .frame(width: island.width, height: island.height)
                // Encoche physique (doit rester invisible dans le noir)
                UnevenRoundedRect(bottomRadius: 6)
                    .fill(Color.black)
                    .frame(width: notch, height: bar)
            }
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .environment(\.themeInWindow, true)
    }

    @ViewBuilder
    private func backdrop(width w: CGFloat) -> some View {
        if settings.gradientEnabled {
            switch settings.notchStyle {
            case .gradient:
                GradientView(settings: settings, notchWidth: notch)
                    .themeTint(theme, notchWidth: notch, protectedHeight: bar)
                    .frame(width: GradientView.barWidth(screenWidth: w, notchWidth: notch, reach: settings.gradientReach), height: bar)
            case .verticalGradient:
                VerticalGradientView(settings: settings)
                    .themeTint(theme, notchWidth: notch, protectedHeight: bar)
                    .frame(height: bar + 34 * settings.gradientReach)
            case .bezel:
                BezelShape(barHeight: bar, radius: CGFloat(settings.bezelRadius) / 2)
                    .fill(Color.black)
                    .themeTint(theme, notchWidth: notch, protectedHeight: bar)
                    .frame(height: bar + CGFloat(settings.bezelRadius) / 2)
            case .glass:
                Color.black.opacity(max(settings.glassTint, 0.3))
                    .themeTint(theme, notchWidth: notch, protectedHeight: bar)
                    .frame(height: bar)
            case .melted:
                EmptyView()
            }
        }
    }
}

/// Vignette d'une matière : une petite île dessinée avec cette matière et la couleur en cours.
struct MaterialTile: View {
    let material: ThemeMaterial
    let style: ThemeStyle
    let selected: Bool

    private let height: CGFloat = 78
    private let island = CGSize(width: 112, height: 54)

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .top) {
                PreviewWallpaper()
                ThemedShape(shape: NotchShape(topRadius: 3, bottomRadius: 15), style: style,
                            notchWidth: 40, protectedHeight: 9, earRadius: 3, size: island, scale: 0.32)
                    .frame(width: island.width, height: island.height)
            }
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .environment(\.themeInWindow, true)
            .overlay(RoundedRectangle(cornerRadius: 9)
                .stroke(selected ? Color.accentColor : Color.secondary.opacity(0.25), lineWidth: selected ? 2.5 : 1))
            Text(material.label)
                .font(.callout.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.primary : Color.secondary)
        }
        .contentShape(Rectangle())
    }
}

/// Pastille d'une couleur.
struct TintSwatch: View {
    let tint: ThemeTint
    let selected: Bool
    let colors: [NSColor]

    private var symbol: String? {
        switch tint {
        case .none: return "circle.slash"
        case .accent: return "apple.logo"
        case .artwork: return "music.note"
        case .custom: return "eyedropper"
        default: return nil
        }
    }

    var body: some View {
        ZStack {
            if colors.isEmpty {
                Circle().fill(Color.black)
            } else {
                Circle().fill(LinearGradient(colors: colors.map { Color(nsColor: $0) },
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(tint == .none ? 0.55 : 1))
                    .shadow(color: .black.opacity(0.35), radius: 1.5)
            }
        }
        .frame(width: 34, height: 34)
        .padding(4)
        .overlay(Circle().stroke(selected ? Color.accentColor : Color.clear, lineWidth: 2.5))
        .contentShape(Circle())
        .help(tint.label)
    }
}

/// Contenu de la section « Thème » des réglages.
struct ThemeSettingsSection: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var theme = ThemeCenter.shared

    private var percent: (Double) -> String { { "\(Int(($0 * 100).rounded())) %" } }

    var body: some View {
        let style = theme.style
        ThemePreview(settings: settings)

        VStack(alignment: .leading, spacing: 10) {
            Text(L("Matière", "Material")).font(.headline)
            HStack(spacing: 12) {
                ForEach(ThemeMaterial.allCases) { material in
                    MaterialTile(material: material, style: variant(of: style, material: material),
                                 selected: settings.themeMaterial == material)
                        .onTapGesture { settings.themeMaterial = material }
                }
            }
        }

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L("Couleur", "Colour")).font(.headline)
                Spacer()
                Text(settings.themeTint.label).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
                ForEach(ThemeTint.allCases) { tint in
                    TintSwatch(tint: tint, selected: settings.themeTint == tint, colors: colors(for: tint))
                        .onTapGesture { settings.themeTint = tint }
                }
            }
        }

        if settings.themeTint == .custom {
            ColorPicker(L("Première couleur", "First colour"), selection: hexBinding(\.themeCustomHex), supportsOpacity: false)
            ColorPicker(L("Seconde couleur du dégradé", "Second gradient colour"), selection: hexBinding(\.themeCustomHex2),
                        supportsOpacity: false)
        }
        if settings.themeTint != .none {
            LabeledSlider(title: L("Force de la couleur", "Colour strength"), value: $settings.themeIntensity,
                          range: 0...1, format: percent)
        }
        if settings.themeMaterial == .frost {
            Picker(L("Épaisseur du verre", "Glass thickness"), selection: $settings.themeFrostThickness) {
                ForEach(FrostThickness.allCases) { thickness in Text(thickness.label).tag(thickness) }
            }
            .pickerStyle(.segmented)
        }
        if settings.themeMaterial.isGlass {
            LabeledSlider(title: L("Transparence du verre", "Glass transparency"), value: $settings.themeGlassSeeThrough,
                          range: 0...1, format: percent)
            LabeledSlider(title: L("Teinte sombre du verre", "Glass dark tint"), value: $settings.themeGlassDim,
                          range: 0...1, format: percent)
        }
        LabeledSlider(title: L("Contour lumineux", "Glowing outline"), value: $settings.themeOutline, range: 0...1) {
            $0 < 0.01 ? L("Aucun", "None") : "\(Int(($0 * 100).rounded())) %"
        }
        if style.hasOutline {
            LabeledSlider(title: L("Fondu du contour vers le haut", "Outline fade towards the top"),
                          value: $settings.themeOutlineFade, range: 0...240) { "\(Int($0.rounded())) pt" }
        }
        if !style.isPlain {
            LabeledSlider(title: L("Fondu vers le noir : hauteur", "Fade to black: height"), value: $settings.themeFade,
                          range: 0.25...3, format: percent)
            LabeledSlider(title: L("Fondu vers le noir : largeur", "Fade to black: width"), value: $settings.themeFadeWidth,
                          range: 0.25...3, format: percent)
            Toggle(L("Garder l'île noire quand elle est repliée", "Keep the island black when it is folded"),
                   isOn: $settings.themeExpandedOnly)
            if style.isGlass || style.hasColor {
                Toggle(L("Appliquer aussi au fond de la barre de menus", "Also apply to the menu bar background"),
                       isOn: $settings.themeBackdrop)
            }
        }

        HStack {
            Text(L("Autour de l'encoche, l'île reste toujours noire : la couleur, le verre et le contour ne naissent qu'en s'en éloignant.", "Around the notch the island always stays black: colour, glass and outline only appear further away."))
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Button(L("Réinitialiser", "Reset")) { settings.resetTheme() }
                .disabled(style.isPlain)
        }
    }

    /// Le thème en cours, avec une autre matière (pour les vignettes).
    private func variant(of style: ThemeStyle, material: ThemeMaterial) -> ThemeStyle {
        var copy = style
        copy.material = material
        return copy
    }

    private func colors(for tint: ThemeTint) -> [NSColor] {
        ThemeStyle.colors(for: tint, customHex: settings.themeCustomHex, customHex2: settings.themeCustomHex2,
                          artwork: theme.artworkAccent)
    }

    private func hexBinding(_ keyPath: ReferenceWritableKeyPath<AppSettings, String>) -> Binding<Color> {
        Binding(get: { Color(nsColor: NSColor(hex: settings[keyPath: keyPath]) ?? .systemPurple) },
                set: { settings[keyPath: keyPath] = NSColor($0).hexString })
    }
}
