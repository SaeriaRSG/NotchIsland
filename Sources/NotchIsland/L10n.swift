import Foundation

/// Langue de l'interface : celle du système par défaut, ou forcée en français / anglais.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, french, english

    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: return L("Langue du système", "System language")
        case .french: return "Français"
        case .english: return "English"
        }
    }
}

enum L10n {
    /// L'interface est-elle en français ?
    static var isFrench: Bool {
        switch AppSettings.shared.language {
        case .french: return true
        case .english: return false
        case .system: return (Locale.preferredLanguages.first ?? "en").lowercased().hasPrefix("fr")
        }
    }

    /// Locale utilisée pour les dates et heures.
    static var locale: Locale {
        switch AppSettings.shared.language {
        case .system: return Locale.autoupdatingCurrent
        case .french: return Locale(identifier: "fr_FR")
        case .english: return Locale(identifier: "en_US")
        }
    }
}

/// Texte traduit : version française, version anglaise.
func L(_ french: String, _ english: String) -> String {
    L10n.isFrench ? french : english
}
