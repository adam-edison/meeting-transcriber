import Core
import Foundation
import os.log

private let logger = Logger(subsystem: AppPaths.logSubsystem, category: "MenuShortcuts")

/// Holds the configured shortcut prefix in Carbon and, while the prefix waits
/// for its second key, holds each action's second key in Carbon too. The
/// second keys are registered only for that short window, so normal typing
/// is not taken from other apps.
///
/// Not started from `AppState.init`: unit tests build `AppState` many times in
/// one process, and registering system-wide keys there would take the user's
/// shortcuts during a test run and collide between states. `activate` is called
/// once by the app shell at launch.
@MainActor
final class MenuShortcutController {
    typealias RegistrarFactory = @MainActor (UInt32) -> any HotkeyRegistering

    /// Carbon hotkey id of the prefix. The action ids start at 2 and the
    /// mic-mute shortcut keeps 1.
    static let prefixCarbonID: UInt32 = 12

    private let settings: AppSettings
    private let notifier: any AppNotifying
    private let overlay: any MenuShortcutOverlayPresenting
    private let chordTimeout: Duration
    private var handler: ((MenuShortcutAction) -> Void)?
    private var registrarFactory: RegistrarFactory = { GlobalHotkeyRegistrar(id: $0) }
    private var prefixRegistrar: (any HotkeyRegistering)?
    private var registeredPrefix: GlobalHotkey?
    /// Already reported refusal for the prefix, so a settings re-apply does not
    /// notify the same failure again.
    private var reportedPrefixFailure: GlobalHotkey?
    private var chordRegistrars: [MenuShortcutAction: any HotkeyRegistering] = [:]
    private var isPending = false
    private var timeoutTask: Task<Void, Never>?

    init(
        settings: AppSettings,
        notifier: any AppNotifying,
        overlay: (any MenuShortcutOverlayPresenting)? = nil,
        chordTimeout: Duration = .seconds(10),
    ) {
        self.settings = settings
        self.notifier = notifier
        self.overlay = overlay ?? MenuShortcutOverlayController()
        self.chordTimeout = chordTimeout
    }

    /// Start holding the configured prefix and watch the settings for changes.
    func activate(
        registrarFactory: @escaping RegistrarFactory = { GlobalHotkeyRegistrar(id: $0) },
        handler: @escaping (MenuShortcutAction) -> Void,
    ) {
        self.registrarFactory = registrarFactory
        self.handler = handler
        apply()
        observe()
    }

    /// Make the held prefix match the settings. Safe to call repeatedly.
    func apply() {
        guard handler != nil else { return }
        cancelChord()
        let desired = settings.menuShortcutPrefix
        if desired == registeredPrefix { return }

        prefixRegistrar?.unregister()
        prefixRegistrar = nil
        registeredPrefix = nil

        guard let desired else {
            reportedPrefixFailure = nil
            return
        }

        let registrar = registrarFactory(Self.prefixCarbonID)
        let accepted = registrar.register(desired) { [weak self] in
            self?.prefixPressed()
        }
        if accepted {
            prefixRegistrar = registrar
            registeredPrefix = desired
            reportedPrefixFailure = nil
        } else {
            logger.warning(
                "menu_shortcut_refused combo=\(desired.displayName, privacy: .public)",
            )
            if reportedPrefixFailure != desired {
                reportedPrefixFailure = desired
                notifier.notify(
                    title: "Shortcut Unavailable",
                    body: "\(desired.displayName) for the shortcut prefix could not be registered. Choose another shortcut in Settings.",
                )
            }
        }
    }

    /// The prefix was pressed: show the hints and hold every configured second
    /// key until one is pressed or the wait runs out.
    private func prefixPressed() {
        guard !isPending else { return }
        var hints: [MenuShortcutHint] = []
        for action in MenuShortcutAction.allCases {
            guard let key = settings.menuChordKey(for: action) else { continue }
            let registrar = registrarFactory(action.carbonID)
            let accepted = registrar.register(key) { [weak self] in
                self?.chordPressed(action)
            }
            if accepted {
                chordRegistrars[action] = registrar
                hints.append(MenuShortcutHint(key: key.displayName, title: action.title))
            } else {
                logger.warning(
                    "menu_shortcut_chord_refused action=\(action.rawValue, privacy: .public) key=\(key.displayName, privacy: .public)",
                )
            }
        }
        guard !hints.isEmpty else { return }

        isPending = true
        overlay.show(prefix: settings.menuShortcutPrefix?.displayName ?? "", items: hints)
        let timeout = chordTimeout
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: timeout)
            guard !Task.isCancelled else { return }
            self?.cancelChord()
        }
    }

    /// A second key was pressed while the prefix waited.
    private func chordPressed(_ action: MenuShortcutAction) {
        guard isPending else { return }
        cancelChord()
        handler?(action)
    }

    /// End the wait, release the second keys, and hide the overlay.
    private func cancelChord() {
        timeoutTask?.cancel()
        timeoutTask = nil
        guard isPending else { return }
        isPending = false
        overlay.hide()
        for registrar in chordRegistrars.values { registrar.unregister() }
        chordRegistrars.removeAll()
    }

    /// `withObservationTracking` is one-shot — re-arm after each fire so every
    /// shortcut change applies immediately.
    private func observe() {
        withObservationTracking {
            _ = settings.menuShortcutPrefix
            _ = settings.menuShortcutKeys
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.apply()
                self.observe()
            }
        }
    }
}
