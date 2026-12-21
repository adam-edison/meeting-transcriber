import AppKit
import Core
import SwiftUI

/// Settings row that captures the shortcut toggling the mic mute during a recording.
struct MicMuteHotkeyRow: View {
    @Binding var hotkey: GlobalHotkey?
    /// Read at each capture, so a shortcut turned off in System Settings meanwhile is allowed.
    var systemShortcuts: () -> [SystemShortcut] = GlobalHotkey.enabledSystemShortcuts
    /// A valid combination already used by a menu-bar action, or nil.
    var takenBy: (GlobalHotkey) -> String? = { _ in nil }

    private static let help = "Works from any app while a recording runs. Needs two of ⌘, ⌃ and ⌥, one with a function key, or F13 to F20 alone; "
        + "common app and macOS shortcuts are refused. Applies from the next recording."

    var body: some View {
        HotkeyRecorderRow(
            title: "Mute Mic Shortcut",
            hotkey: $hotkey,
            systemShortcuts: systemShortcuts,
            takenBy: takenBy,
            buttonIdentifier: A11yID.micMuteHotkeyButton,
            conflictIdentifier: A11yID.micMuteHotkeyConflict,
            help: Self.help,
        )
    }

    typealias CaptureOutcome = HotkeyRecorderRow.CaptureOutcome

    /// What one key press does while capturing, apart from the event monitor so a test can drive it.
    static func capture(
        keyCode: UInt16, modifiers: NSEvent.ModifierFlags, characters: String?,
        systemShortcuts: () -> [SystemShortcut],
    ) -> CaptureOutcome {
        HotkeyRecorderRow.capture(
            keyCode: keyCode, modifiers: modifiers, characters: characters, systemShortcuts: systemShortcuts,
        )
    }
}
