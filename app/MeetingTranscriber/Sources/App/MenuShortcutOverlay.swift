import AppKit
import SwiftUI

/// One row of the shortcut hint overlay: the second key and what it does.
struct MenuShortcutHint: Equatable {
    let key: String
    let title: String
}

/// What the controller shows while the shortcut prefix waits for a second key.
@MainActor
protocol MenuShortcutOverlayPresenting: AnyObject {
    func show(prefix: String, items: [MenuShortcutHint])
    func hide()
}

/// Borderless, click-through, non-activating panel near the top of the screen
/// that lists the second keys while the prefix waits for one.
@MainActor
final class MenuShortcutOverlayController: MenuShortcutOverlayPresenting {
    static let panelIdentifier = NSUserInterfaceItemIdentifier("menuShortcutOverlay")
    private static let width: CGFloat = 380
    private static let rowHeight: CGFloat = 28
    private static let chromeHeight: CGFloat = 60
    private static let topMargin: CGFloat = 80
    private var panel: NSPanel?

    func show(prefix: String, items: [MenuShortcutHint]) {
        let size = NSSize(
            width: Self.width,
            height: Self.chromeHeight + CGFloat(items.count) * Self.rowHeight,
        )
        let panel = ensurePanel(size: size)
        let host = NSHostingView(rootView: MenuShortcutOverlayView(prefix: prefix, items: items))
        host.frame = NSRect(origin: .zero, size: size)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        panel.setContentSize(size)
        position(panel, size: size)
        panel.orderFrontRegardless()
    }

    func hide() {
        panel?.orderOut(nil)
    }

    private func ensurePanel(size: NSSize) -> NSPanel {
        if let panel { return panel }
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false,
        )
        panel.identifier = Self.panelIdentifier
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = true
        self.panel = panel
        return panel
    }

    private func position(_ panel: NSPanel, size: NSSize) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        panel.setFrame(
            NSRect(
                x: visible.midX - size.width / 2,
                y: visible.maxY - size.height - Self.topMargin,
                width: size.width,
                height: size.height,
            ),
            display: true,
        )
    }
}

/// The hint list shown while the shortcut prefix waits for a second key.
struct MenuShortcutOverlayView: View {
    let prefix: String
    let items: [MenuShortcutHint]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(prefix.isEmpty ? "Press a key" : "Press a key after \(prefix)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.bottom, 2)
            ForEach(items, id: \.key) { item in
                HStack(spacing: 10) {
                    Text(item.key)
                        .font(.system(.callout, design: .monospaced).weight(.semibold))
                        .frame(minWidth: 22)
                        .padding(.vertical, 2)
                        .padding(.horizontal, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(0.12)),
                        )
                    Text(item.title)
                        .font(.callout)
                    Spacer(minLength: 0)
                }
                .frame(height: 22)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12).fill(.regularMaterial))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.15)))
    }
}
