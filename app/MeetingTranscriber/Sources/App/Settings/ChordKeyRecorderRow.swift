import AppKit
import Core
import SwiftUI

/// Settings row that captures the second key of a chord shortcut.
struct ChordKeyRecorderRow: View {
    let title: String
    @Binding var key: GlobalHotkey?
    /// A valid key already held by another action, the prefix or mic mute, or nil.
    var takenBy: (GlobalHotkey) -> String? = { _ in nil }
    var buttonIdentifier: String?
    var conflictIdentifier: String?
    @State private var isCapturing = false
    @State private var monitor: Any?
    @State private var conflict: String?

    static let help = "A single key with no ⌘, ⌃ or ⌥. Press it after the shortcut prefix. F1 to F20 work too."

    private var buttonTitle: String {
        if isCapturing { return "Press a Key…" }
        return key?.displayName ?? "Set Key"
    }

    var body: some View {
        Group {
            LabeledContent(title) {
                HStack {
                    Button(buttonTitle) {
                        isCapturing ? stopCapturing() : startCapturing()
                    }
                    .accessibilityIdentifierIfPresent(buttonIdentifier)

                    if key != nil, !isCapturing {
                        Button("Clear") {
                            key = nil
                            conflict = nil
                        }
                    }
                }
            }
            if let conflict {
                Label(conflict, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .accessibilityIdentifierIfPresent(conflictIdentifier)
            }
        }
        .help(Self.help)
        .onDisappear { stopCapturing() }
    }

    private func startCapturing() {
        isCapturing = true
        conflict = nil
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            switch Self.capture(
                keyCode: event.keyCode,
                modifiers: event.modifierFlags,
                characters: event.characters(byApplyingModifiers: []) ?? event.charactersIgnoringModifiers,
                takenBy: takenBy,
            ) {
            case .keepListening: return nil
            case .cancel: break
            case let .refuse(reason): conflict = reason
            case let .accept(captured): key = captured
            }
            stopCapturing()
            return nil
        }
    }

    enum CaptureOutcome: Equatable {
        case keepListening, cancel
        case refuse(String)
        case accept(GlobalHotkey)
    }

    /// What one key press does while capturing, apart from the event monitor so a test can drive it.
    static func capture(
        keyCode: UInt16, modifiers: NSEvent.ModifierFlags, characters: String?,
        takenBy: (GlobalHotkey) -> String? = { _ in nil },
    ) -> CaptureOutcome {
        if keyCode == 53 { return .cancel }
        if !modifiers.isDisjoint(with: [.command, .control, .option]) {
            return .refuse("Use a single key with no ⌘, ⌃ or ⌥.")
        }
        guard let captured = GlobalHotkey(chordKeyCode: keyCode, characters: characters) else {
            return .keepListening
        }
        if let reason = takenBy(captured) { return .refuse(reason) }
        return .accept(captured)
    }

    private func stopCapturing() {
        isCapturing = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

private extension View {
    @ViewBuilder
    func accessibilityIdentifierIfPresent(_ identifier: String?) -> some View {
        if let identifier {
            accessibilityIdentifier(identifier)
        } else {
            self
        }
    }
}
