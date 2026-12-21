import Carbon.HIToolbox
import Foundation

/// One menu-bar action whose shortcut is the shortcut prefix followed by a
/// single key. Only the prefix is held globally; the second keys are held only
/// while the prefix waits for one.
package enum MenuShortcutAction: String, CaseIterable, Identifiable {
    case recordApp
    case stopRecording

    package var id: String {
        rawValue
    }

    package var title: String {
        switch self {
        case .recordApp: "Record App..."
        case .stopRecording: "Stop Recording"
        }
    }

    /// The title for conflict messages, without the menu-item ellipsis.
    package var conflictName: String {
        title.hasSuffix("...") ? String(title.dropLast(3)) : title
    }

    /// The single key pressed after the prefix. All defaults are distinct, so
    /// none needs a modifier and only the prefix is reserved from other apps.
    package var defaultChordKey: GlobalHotkey? {
        switch self {
        case .recordApp: Self.chord(kVK_ANSI_R, "r")
        case .stopRecording: Self.chord(kVK_ANSI_X, "x")
        }
    }

    /// The one global shortcut the app holds by default. Press it, then the
    /// second key of an action.
    package static let defaultPrefix: GlobalHotkey? = GlobalHotkey(
        keyCode: UInt32(kVK_ANSI_D), carbonModifiers: UInt32(controlKey | optionKey | shiftKey), displayName: "⌃⌥⇧D",
    )

    /// Carbon hotkey id, unique per action. The ids are used only while the
    /// prefix waits for a second key. `GlobalHotkey.carbonID` (1) stays
    /// reserved for the mic-mute shortcut and `MenuShortcutController.prefixCarbonID`
    /// for the prefix.
    package var carbonID: UInt32 {
        switch self {
        case .recordApp: 2
        case .stopRecording: 3
        }
    }

    private static func chord(_ keyCode: Int, _ character: String) -> GlobalHotkey? {
        GlobalHotkey(chordKeyCode: UInt16(keyCode), characters: character)
    }
}
