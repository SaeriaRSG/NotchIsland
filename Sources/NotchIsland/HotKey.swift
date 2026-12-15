import AppKit
import Carbon.HIToolbox

/// Raccourcis proposés pour ouvrir / fermer l'île au clavier.
/// L'API Carbon `RegisterEventHotKey` ne demande aucune autorisation (contrairement à un CGEvent tap).
enum HotKeyChoice: String, CaseIterable, Identifiable {
    case none
    case optionCommandN
    case optionCommandI
    case controlOptionSpace
    case controlOptionCommandN

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: return L("Aucun", "None")
        case .optionCommandN: return "⌥⌘N"
        case .optionCommandI: return "⌥⌘I"
        case .controlOptionSpace: return L("⌃⌥Espace", "⌃⌥Space")
        case .controlOptionCommandN: return "⌃⌥⌘N"
        }
    }

    /// Code de touche et modificateurs Carbon.
    var combo: (keyCode: UInt32, modifiers: UInt32)? {
        switch self {
        case .none: return nil
        case .optionCommandN: return (UInt32(kVK_ANSI_N), UInt32(optionKey | cmdKey))
        case .optionCommandI: return (UInt32(kVK_ANSI_I), UInt32(optionKey | cmdKey))
        case .controlOptionSpace: return (UInt32(kVK_Space), UInt32(controlKey | optionKey))
        case .controlOptionCommandN: return (UInt32(kVK_ANSI_N), UInt32(controlKey | optionKey | cmdKey))
        }
    }
}

/// Raccourci clavier global unique : appelle `handler` à chaque appui, quelle que soit l'app au premier plan.
@MainActor
final class GlobalHotKey {
    private var ref: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?
    private let handler: () -> Void

    init(handler: @escaping () -> Void) {
        self.handler = handler
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let userData else { return noErr }
            let hotKey = Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async { hotKey.handler() }
            return noErr
        }, 1, &spec, context, &eventHandler)
    }

    /// Remplace le raccourci actif. Renvoie `false` si macOS le refuse (déjà pris par une autre app).
    @discardableResult
    func register(_ choice: HotKeyChoice) -> Bool {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        guard let combo = choice.combo else { return true }
        let id = EventHotKeyID(signature: OSType(0x4E49_534C), id: 1) // « NISL »
        let status = RegisterEventHotKey(combo.keyCode, combo.modifiers, id, GetApplicationEventTarget(), 0, &ref)
        return status == noErr
    }
}
