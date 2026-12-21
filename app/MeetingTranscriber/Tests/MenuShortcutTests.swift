@testable import Core
@testable import MeetingTranscriber
import Carbon.HIToolbox
import XCTest

@MainActor
final class MenuShortcutTests: XCTestCase {
    @MainActor
    private final class SpyRegistrar: HotkeyRegistering {
        var accepts = true
        private(set) var registered: GlobalHotkey?
        private(set) var action: (() -> Void)?
        private(set) var unregisterCount = 0

        func register(_ hotkey: GlobalHotkey, action: @escaping () -> Void) -> Bool {
            guard accepts else { return false }
            registered = hotkey
            self.action = action
            return true
        }

        func unregister() {
            if registered != nil { unregisterCount += 1 }
            registered = nil
            action = nil
        }
    }

    @MainActor
    private final class RegistrarSpy {
        private(set) var registrars: [UInt32: SpyRegistrar] = [:]
        var accepts = true

        func factory(id: UInt32) -> SpyRegistrar {
            let registrar = SpyRegistrar()
            registrar.accepts = accepts
            registrars[id] = registrar
            return registrar
        }
    }

    @MainActor
    private final class SpyOverlay: MenuShortcutOverlayPresenting {
        private(set) var shows: [(prefix: String, items: [MenuShortcutHint])] = []
        private(set) var hideCount = 0

        func show(prefix: String, items: [MenuShortcutHint]) {
            shows.append((prefix, items))
        }

        func hide() {
            hideCount += 1
        }
    }

    // MARK: - Settings

    func testDefaultsAreOnePrefixAndDistinctSingleKeys() throws {
        let settings = try makeIsolatedSettings()

        let prefix = try XCTUnwrap(settings.menuShortcutPrefix)
        XCTAssertEqual(prefix.displayName, "⌃⌥⇧D")
        XCTAssertNil(prefix.conflict(with: []), "prefix default must be a valid global shortcut")

        XCTAssertEqual(settings.menuChordKey(for: .recordApp)?.displayName, "R")
        XCTAssertEqual(settings.menuChordKey(for: .stopRecording)?.displayName, "X")
        XCTAssertEqual(MenuShortcutAction.allCases, [.recordApp, .stopRecording])

        var names: [String] = []
        for action in MenuShortcutAction.allCases {
            let key = try XCTUnwrap(settings.menuChordKey(for: action), action.rawValue)
            XCTAssertEqual(key.carbonModifiers, 0, action.rawValue)
            names.append(key.displayName)
        }
        XCTAssertEqual(Set(names).count, MenuShortcutAction.allCases.count)

        let ids = MenuShortcutAction.allCases.map(\.carbonID)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertFalse(ids.contains(GlobalHotkey.carbonID))
        XCTAssertFalse(ids.contains(MenuShortcutController.prefixCarbonID))
        XCTAssertNotEqual(GlobalHotkey.carbonID, MenuShortcutController.prefixCarbonID)
    }

    func testSeedingSkipsTheDefaultPrefixWhenTheMicMuteShortcutHoldsIt() throws {
        let suite = "MenuShortcutTests-\(getpid())-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(DefaultsSuite.open(suite))
        addTeardownBlock { DefaultsSuite.remove(suite) }
        let mic = try XCTUnwrap(
            GlobalHotkey(keyCode: UInt16(kVK_ANSI_D), modifiers: [.control, .option, .shift], characters: "d"),
        )
        AppSettings(defaults: defaults).micMuteHotkey = mic

        let settings = AppSettings(defaults: defaults)

        XCTAssertNil(settings.menuShortcutPrefix)
        XCTAssertNotNil(settings.menuChordKey(for: .recordApp))
    }

    func testAClearedPrefixStaysClearedAcrossLaunches() throws {
        let suite = "MenuShortcutTests-\(getpid())-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(DefaultsSuite.open(suite))
        addTeardownBlock { DefaultsSuite.remove(suite) }
        let settings = AppSettings(defaults: defaults)
        XCTAssertNotNil(settings.menuShortcutPrefix)

        settings.menuShortcutPrefix = nil

        XCTAssertNil(AppSettings(defaults: defaults).menuShortcutPrefix)
    }

    func testACustomPrefixPersists() throws {
        let suite = "MenuShortcutTests-\(getpid())-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(DefaultsSuite.open(suite))
        addTeardownBlock { DefaultsSuite.remove(suite) }
        let settings = AppSettings(defaults: defaults)
        let custom = try XCTUnwrap(
            GlobalHotkey(keyCode: UInt16(kVK_ANSI_K), modifiers: [.control, .option, .shift], characters: "k"),
        )

        settings.menuShortcutPrefix = custom

        XCTAssertEqual(AppSettings(defaults: defaults).menuShortcutPrefix, custom)
    }

    func testAClearedChordKeyStaysClearedAcrossLaunches() throws {
        let suite = "MenuShortcutTests-\(getpid())-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(DefaultsSuite.open(suite))
        addTeardownBlock { DefaultsSuite.remove(suite) }
        let settings = AppSettings(defaults: defaults)
        XCTAssertNotNil(settings.menuChordKey(for: .stopRecording))

        settings.setMenuChordKey(nil, for: .stopRecording)

        XCTAssertNil(AppSettings(defaults: defaults).menuChordKey(for: .stopRecording))
    }

    func testACustomChordKeyPersists() throws {
        let suite = "MenuShortcutTests-\(getpid())-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(DefaultsSuite.open(suite))
        addTeardownBlock { DefaultsSuite.remove(suite) }
        let settings = AppSettings(defaults: defaults)
        let custom = try XCTUnwrap(GlobalHotkey(chordKeyCode: UInt16(kVK_ANSI_K), characters: "k"))

        settings.setMenuChordKey(custom, for: .stopRecording)

        XCTAssertEqual(AppSettings(defaults: defaults).menuChordKey(for: .stopRecording), custom)
    }

    func testAnotherActionsChordKeyIsRefused() throws {
        let settings = try makeIsolatedSettings()
        let recordApp = try XCTUnwrap(settings.menuChordKey(for: .recordApp))

        XCTAssertEqual(
            settings.menuChordKeyConflict(recordApp, action: .stopRecording),
            "Already used by Record App.",
        )
        XCTAssertNil(settings.menuChordKeyConflict(recordApp, action: .recordApp))
    }

    func testThePrefixAndTheMicMuteShortcutConflictBothWays() throws {
        let settings = try makeIsolatedSettings()
        let prefix = try XCTUnwrap(settings.menuShortcutPrefix)
        let mic = try XCTUnwrap(GlobalHotkey(keyCode: 46, modifiers: [.control, .option], characters: "m"))
        settings.micMuteHotkey = mic

        XCTAssertEqual(
            settings.menuPrefixConflict(mic),
            "Already used by Mute Mic Shortcut.",
        )
        XCTAssertEqual(
            settings.micMuteHotkeyConflict(prefix),
            "Already used by Shortcut Prefix.",
        )
    }

    func testTheRecorderRefusesACombinationAnotherActionHolds() {
        let outcome = HotkeyRecorderRow.capture(
            keyCode: UInt16(kVK_ANSI_S), modifiers: [.control, .option], characters: "s",
            systemShortcuts: { [] },
            takenBy: { _ in "Already used by Mute Mic Shortcut." },
        )

        XCTAssertEqual(outcome, .refuse("Already used by Mute Mic Shortcut."))
    }

    func testChordKeyRecorderAcceptsOneKeyAndRefusesModifiers() {
        let accepted = ChordKeyRecorderRow.capture(
            keyCode: UInt16(kVK_ANSI_R), modifiers: [], characters: "r",
        )
        XCTAssertEqual(accepted, .accept(GlobalHotkey(chordKeyCode: UInt16(kVK_ANSI_R), characters: "r")!))

        let withCommand = ChordKeyRecorderRow.capture(
            keyCode: UInt16(kVK_ANSI_R), modifiers: [.command], characters: "r",
        )
        XCTAssertEqual(withCommand, .refuse("Use a single key with no ⌘, ⌃ or ⌥."))

        let duplicate = ChordKeyRecorderRow.capture(
            keyCode: UInt16(kVK_ANSI_R), modifiers: [], characters: "r",
            takenBy: { _ in "Already used by Record App..." },
        )
        XCTAssertEqual(duplicate, .refuse("Already used by Record App..."))

        XCTAssertEqual(
            ChordKeyRecorderRow.capture(keyCode: 53, modifiers: [], characters: nil),
            .cancel,
        )
    }

    // MARK: - Controller

    func testActivateRegistersOnlyThePrefix() throws {
        let settings = try makeIsolatedSettings()
        let spy = RegistrarSpy()
        let controller = MenuShortcutController(settings: settings, notifier: RecordingNotifier(), overlay: SpyOverlay())
        controller.activate(registrarFactory: { spy.factory(id: $0) }) { _ in }

        XCTAssertEqual(spy.registrars.count, 1)
        XCTAssertEqual(spy.registrars[MenuShortcutController.prefixCarbonID]?.registered, settings.menuShortcutPrefix)
        for action in MenuShortcutAction.allCases {
            XCTAssertNil(spy.registrars[action.carbonID]?.registered, action.rawValue)
        }
    }

    func testThePrefixShowsHintsAndTheSecondKeyRunsTheAction() throws {
        let settings = try makeIsolatedSettings()
        let spy = RegistrarSpy()
        let overlay = SpyOverlay()
        let controller = MenuShortcutController(settings: settings, notifier: RecordingNotifier(), overlay: overlay)
        var pressed: [MenuShortcutAction] = []
        controller.activate(registrarFactory: { spy.factory(id: $0) }) { action in pressed.append(action) }

        spy.registrars[MenuShortcutController.prefixCarbonID]?.action?()

        XCTAssertEqual(overlay.shows.count, 1)
        XCTAssertEqual(overlay.shows.first?.prefix, "⌃⌥⇧D")
        XCTAssertEqual(
            overlay.shows.first?.items,
            MenuShortcutAction.allCases.compactMap { action in
                settings.menuChordKey(for: action).map {
                    MenuShortcutHint(key: $0.displayName, title: action.title)
                }
            },
        )
        for action in MenuShortcutAction.allCases {
            XCTAssertEqual(spy.registrars[action.carbonID]?.registered, settings.menuChordKey(for: action))
        }

        spy.registrars[MenuShortcutAction.recordApp.carbonID]?.action?()

        XCTAssertEqual(pressed, [.recordApp])
        XCTAssertEqual(overlay.hideCount, 1)
        for action in MenuShortcutAction.allCases {
            XCTAssertNil(spy.registrars[action.carbonID]?.registered, action.rawValue)
        }
    }

    func testAClearedSecondKeyIsNotListedOrHeld() throws {
        let settings = try makeIsolatedSettings()
        let spy = RegistrarSpy()
        let overlay = SpyOverlay()
        let controller = MenuShortcutController(settings: settings, notifier: RecordingNotifier(), overlay: overlay)
        controller.activate(registrarFactory: { spy.factory(id: $0) }) { _ in }
        settings.setMenuChordKey(nil, for: .stopRecording)
        controller.apply()

        spy.registrars[MenuShortcutController.prefixCarbonID]?.action?()

        XCTAssertNil(spy.registrars[MenuShortcutAction.stopRecording.carbonID]?.registered)
        XCTAssertFalse(overlay.shows.first?.items.contains { $0.title == MenuShortcutAction.stopRecording.title } ?? true)
    }

    func testTheWaitEndsAfterTheTimeout() async throws {
        let settings = try makeIsolatedSettings()
        let spy = RegistrarSpy()
        let overlay = SpyOverlay()
        let controller = MenuShortcutController(
            settings: settings, notifier: RecordingNotifier(), overlay: overlay, chordTimeout: .milliseconds(40),
        )
        controller.activate(registrarFactory: { spy.factory(id: $0) }) { _ in }

        spy.registrars[MenuShortcutController.prefixCarbonID]?.action?()
        XCTAssertNotNil(spy.registrars[MenuShortcutAction.stopRecording.carbonID]?.registered)

        for _ in 0 ..< 50 where spy.registrars[MenuShortcutAction.stopRecording.carbonID]?.registered != nil {
            try await Task.sleep(for: .milliseconds(10))
        }

        XCTAssertNil(spy.registrars[MenuShortcutAction.stopRecording.carbonID]?.registered)
        XCTAssertEqual(overlay.hideCount, 1)
    }

    func testAClearedPrefixIsUnregistered() throws {
        let settings = try makeIsolatedSettings()
        let spy = RegistrarSpy()
        let controller = MenuShortcutController(settings: settings, notifier: RecordingNotifier(), overlay: SpyOverlay())
        controller.activate(registrarFactory: { spy.factory(id: $0) }) { _ in }
        let first = try XCTUnwrap(spy.registrars[MenuShortcutController.prefixCarbonID])

        settings.menuShortcutPrefix = nil
        controller.apply()

        XCTAssertNil(first.registered)
        XCTAssertEqual(first.unregisterCount, 1)
    }

    func testAChangedPrefixIsReregistered() throws {
        let settings = try makeIsolatedSettings()
        let spy = RegistrarSpy()
        let controller = MenuShortcutController(settings: settings, notifier: RecordingNotifier(), overlay: SpyOverlay())
        controller.activate(registrarFactory: { spy.factory(id: $0) }) { _ in }
        let custom = try XCTUnwrap(
            GlobalHotkey(keyCode: UInt16(kVK_ANSI_K), modifiers: [.control, .option, .shift], characters: "k"),
        )

        settings.menuShortcutPrefix = custom
        controller.apply()

        XCTAssertEqual(spy.registrars[MenuShortcutController.prefixCarbonID]?.registered, custom)
    }

    func testASettingsChangeAppliesWithoutAnExplicitApply() async throws {
        let settings = try makeIsolatedSettings()
        let spy = RegistrarSpy()
        let controller = MenuShortcutController(settings: settings, notifier: RecordingNotifier(), overlay: SpyOverlay())
        controller.activate(registrarFactory: { spy.factory(id: $0) }) { _ in }

        settings.menuShortcutPrefix = nil
        for _ in 0 ..< 50 where spy.registrars[MenuShortcutController.prefixCarbonID]?.registered != nil {
            try await Task.sleep(for: .milliseconds(10))
        }

        XCTAssertNil(spy.registrars[MenuShortcutController.prefixCarbonID]?.registered)
    }

    func testARefusedPrefixIsToldOnce() throws {
        let settings = try makeIsolatedSettings()
        let spy = RegistrarSpy()
        spy.accepts = false
        let notifier = RecordingNotifier()
        let controller = MenuShortcutController(settings: settings, notifier: notifier, overlay: SpyOverlay())
        controller.activate(registrarFactory: { spy.factory(id: $0) }) { _ in }

        controller.apply()
        controller.apply()

        XCTAssertEqual(notifier.calls.filter { $0.title == "Shortcut Unavailable" }.count, 1)
    }
}
