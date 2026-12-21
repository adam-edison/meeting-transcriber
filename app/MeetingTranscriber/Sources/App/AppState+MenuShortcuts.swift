import Core
import Foundation

extension AppState {
    /// Start the global menu shortcuts. Called once by the app shell at launch,
    /// not from `init`, so tests that build `AppState` never take system keys.
    func activateMenuShortcuts(
        registrarFactory: @escaping MenuShortcutController.RegistrarFactory = { GlobalHotkeyRegistrar(id: $0) },
    ) {
        menuShortcuts.activate(registrarFactory: registrarFactory) { [weak self] action in
            self?.performMenuShortcut(action)
        }
    }

    /// Run one menu-bar action from its chord shortcut, with the same guards
    /// the menu applies by disabling or hiding an item.
    func performMenuShortcut(_ action: MenuShortcutAction) {
        switch action {
        case .recordApp:
            guard canStartManualRecording else { return }
            NotificationCenter.default.post(name: .showRecordApp, object: nil)
        case .stopRecording:
            guard isManualRecording else { return }
            Task { [weak self] in await self?.watching.stopManualRecording() }
        }
    }

    /// Same window in which the menu offers "Record Microphone" and "Record App...".
    private var canStartManualRecording: Bool {
        let state = currentStatus?.state ?? .idle
        return !watching.isManualRecording && state != .recording
    }
}
