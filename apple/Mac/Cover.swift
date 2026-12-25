import AppKit
import ForceCore
import SwiftUI

/// Covers every display. A non-activating panel sits over another app's full-screen space without
/// switching to it, and hands the keyboard straight back when it closes (D18). It never locks the Mac.
final class Cover
{
    private let model: ForceModel
    private let close: () -> Void
    private var panels: [CoverPanel] = []

    init(model: ForceModel, close: @escaping () -> Void)
    {
        self.model = model
        self.close = close
    }

    var isUp: Bool {
        !panels.isEmpty
    }

    func show()
    {
        guard !isUp else {
            main?.makeKeyAndOrderFront(nil)
            return
        }
        model.goToToday()
        build(settling: true)
    }

    func hide()
    {
        for panel in panels {
            panel.close()
        }
        panels = []
    }

    /// The last tick stays on screen for half a second. Taking it back in that time keeps the list up.
    func finish(slowly: Bool)
    {
        guard slowly else {
            hide()
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, self.isUp, self.model.openToday == 0 else {
                return
            }
            self.close()
        }
    }

    /// A display was plugged in, pulled out or resized.
    func fitScreens()
    {
        guard isUp else {
            return
        }
        hide()
        build(settling: false)
    }

    private var main: CoverPanel? {
        panels.first
    }

    private func build(settling: Bool)
    {
        let mouse = NSEvent.mouseLocation
        let first = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        let screens = NSScreen.screens.sorted { a, _ in a == first }
        panels = screens.map { screen in
            let panel = CoverPanel(screen: screen, settling: settling)
            if screen == first {
                panel.takesKeys = true
                panel.onEscape = close
                let host = NSHostingView(rootView: content)
                host.sizingOptions = []
                panel.contentView = host
            }
            return panel
        }
        for panel in panels.dropFirst() {
            panel.orderFrontRegardless()
        }
        main?.orderFrontRegardless()
        main?.makeKey()
        if settling, let main {
            // The panel opens without activating Force, so a screen reader has to be told.
            NSAccessibility.post(element: main, notification: .announcementRequested, userInfo: [
                .announcement: "Force, \(model.openToday ?? 0) left today",
                .priority: NSAccessibilityPriorityLevel.high.rawValue,
            ])
        }
    }

    private var content: some View {
        ListView(model: model, notNow: close)
            .padding(.vertical, 56)
            .background(Ash.bg)
            .preferredColorScheme(.dark)
    }
}

final class CoverPanel: NSPanel
{
    var onEscape: (() -> Void)?
    /// Only the panel with the list. A click on a blank display then leaves Esc working.
    var takesKeys = false
    private let readyAt: TimeInterval

    /// `settling` drops keys and clicks for a moment, so a sentence being typed into another app
    /// can't tick a habit or close the list before it has been seen.
    init(screen: NSScreen, settling: Bool)
    {
        readyAt = ProcessInfo.processInfo.systemUptime + (settling ? 0.8 : 0)
        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        setFrame(screen.frame, display: false)
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        backgroundColor = NSColor(Ash.bg)
        appearance = NSAppearance(named: .darkAqua)
        title = "Force"
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        hasShadow = false
        animationBehavior = .none
    }

    override var canBecomeKey: Bool {
        takesKeys
    }

    override func sendEvent(_ event: NSEvent)
    {
        switch event.type {
        case .keyDown, .leftMouseDown:
            guard event.timestamp >= readyAt else {
                return
            }
        default:
            break
        }
        super.sendEvent(event)
    }

    override func cancelOperation(_ sender: Any?)
    {
        onEscape?()
    }
}
