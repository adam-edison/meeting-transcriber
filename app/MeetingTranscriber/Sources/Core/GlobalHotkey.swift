import Carbon.HIToolbox

/// A key combination that works while another app is frontmost.
///
/// The stored shape, which `AppSettings` persists, and the checks that need no
/// AppKit. Capturing one from a key event, the conflict rules and the Carbon
/// registration are in `GlobalHotkey+Keyboard.swift`.
package struct GlobalHotkey: Codable, Equatable {
    package let keyCode: UInt32
    package let carbonModifiers: UInt32
    /// As typed, for example "⌃⌥M". Stored because a key code alone cannot be
    /// named without the keyboard layout that produced it.
    package let displayName: String

    package init(keyCode: UInt32, carbonModifiers: UInt32, displayName: String) {
        self.keyCode = keyCode
        self.carbonModifiers = carbonModifiers
        self.displayName = displayName
    }

    /// F1 to F20 in order. By key code, because arrows, Home and End carry the
    /// `.function` flag too.
    package static let functionKeyCodes = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ].map(UInt32.init)

    /// A single key with no modifiers, for the second key of a chord shortcut.
    /// F1 to F20 are allowed; any other key must type exactly one non-space
    /// character.
    package init?(chordKeyCode keyCode: UInt16, characters: String?) {
        if let index = Self.functionKeyCodes.firstIndex(of: UInt32(keyCode)) {
            self.keyCode = UInt32(keyCode)
            carbonModifiers = 0
            displayName = "F\(index + 1)"
            return
        }
        guard let characters, characters.count == 1,
              let scalar = characters.unicodeScalars.first,
              !CharacterSet.whitespacesAndNewlines.contains(scalar),
              !CharacterSet.controlCharacters.contains(scalar) else { return nil }
        self.keyCode = UInt32(keyCode)
        carbonModifiers = 0
        let upper = characters.uppercased()
        displayName = upper.count == 1 ? upper : characters
    }

    /// Same key on the same keyboard position and the same four modifiers; bits
    /// beyond those (such as Fn) are ignored, as in `matches`.
    package func isSameCombination(as other: GlobalHotkey) -> Bool {
        let mask = UInt32(cmdKey | shiftKey | optionKey | controlKey)
        return keyCode == other.keyCode
            && carbonModifiers & mask == other.carbonModifiers & mask
    }
}
