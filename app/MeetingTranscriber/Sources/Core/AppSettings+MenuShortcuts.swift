import Foundation

extension AppSettings {
    package static func defaultMenuShortcutKeys() -> [String: GlobalHotkey] {
        Dictionary(uniqueKeysWithValues: MenuShortcutAction.allCases.compactMap { action in
            action.defaultChordKey.map { (action.rawValue, $0) }
        })
    }

    package func menuChordKey(for action: MenuShortcutAction) -> GlobalHotkey? {
        menuShortcutKeys[action.rawValue]
    }

    package func setMenuChordKey(_ key: GlobalHotkey?, for action: MenuShortcutAction) {
        var updated = menuShortcutKeys
        if let key {
            updated[action.rawValue] = key
        } else {
            updated.removeValue(forKey: action.rawValue)
        }
        guard updated != menuShortcutKeys else { return }
        menuShortcutKeys = updated
    }

    /// Why `prefix` cannot be the shortcut prefix: another global shortcut of
    /// this app holds it. macOS and common app shortcuts are checked by the
    /// recorder (`GlobalHotkey.conflict`).
    package func menuPrefixConflict(_ prefix: GlobalHotkey) -> String? {
        if let mic = micMuteHotkey, mic.isSameCombination(as: prefix) {
            return "Already used by Mute Mic Shortcut."
        }
        for action in MenuShortcutAction.allCases {
            if let key = menuChordKey(for: action), key.isSameCombination(as: prefix) {
                return "Already used by \(action.conflictName)."
            }
        }
        return nil
    }

    /// Why `key` cannot be the second key of `action`: the prefix, the mic-mute
    /// shortcut, or another action already holds it.
    package func menuChordKeyConflict(_ key: GlobalHotkey, action: MenuShortcutAction) -> String? {
        if let prefix = menuShortcutPrefix, prefix.isSameCombination(as: key) {
            return "Already used by Shortcut Prefix."
        }
        if let mic = micMuteHotkey, mic.isSameCombination(as: key) {
            return "Already used by Mute Mic Shortcut."
        }
        for candidate in MenuShortcutAction.allCases where candidate != action {
            if let existing = menuChordKey(for: candidate), existing.isSameCombination(as: key) {
                return "Already used by \(candidate.conflictName)."
            }
        }
        return nil
    }

    /// The mic-mute row's counterpart: the prefix or a menu action's second
    /// key already holds `hotkey`.
    package func micMuteHotkeyConflict(_ hotkey: GlobalHotkey) -> String? {
        if let prefix = menuShortcutPrefix, prefix.isSameCombination(as: hotkey) {
            return "Already used by Shortcut Prefix."
        }
        for action in MenuShortcutAction.allCases {
            if let key = menuChordKey(for: action), key.isSameCombination(as: hotkey) {
                return "Already used by \(action.conflictName)."
            }
        }
        return nil
    }
}
