import AppKit
import ForceCore
import ServiceManagement
import SwiftUI

/// The menu bar app. It watches the clock and the machine, and asks `Store` whether the takeover is
/// due. It keeps no gate state of its own (D8): asking a hundred times gives the answer once would.
final class MacApp: NSObject, NSApplicationDelegate, NSWindowDelegate
{
    private let model = ForceModel(folder: MacApp.folder)
    private lazy var takeover = Cover(model: model) { [weak self] in self?.closeTakeover() }
    private lazy var reminders = Reminders(model: model)
    private var statusItem: NSStatusItem?
    private var window: NSWindow?
    private var timer: DispatchSourceTimer?

    /// `-folder PATH` runs Force on another list, for trying things out. It leaves reminders alone, because
    /// macOS keeps one set for both lists.
    private static let isTrial = UserDefaults.standard.string(forKey: "folder") != nil
    private static let folder: URL = {
        if let path = UserDefaults.standard.string(forKey: "folder") {
            return URL(filePath: path, directoryHint: .isDirectory)
        }
        return URL.applicationSupportDirectory.appending(path: "com.clupai.force", directoryHint: .isDirectory)
    }()

    func applicationDidFinishLaunching(_ notification: Notification)
    {
        NSApp.setActivationPolicy(.accessory)
        NSApp.mainMenu = Self.menu()
        addStatusItem()
        model.onChange = { [weak self] in
            self?.look()
            self?.remind()
        }
        model.onFirstList = { [weak self] in
            try? SMAppService.mainApp.register()
            if !Self.isTrial {
                Task { await self?.reminders.ask() }
            }
        }
        if !Self.isTrial {
            reminders.onDone = { [weak self] id, day in self?.model.tick(id, on: day) }
            reminders.onOpen = { [weak self] in self?.showWindow() }
        }
        watch()
        woke()
        if !model.hasHabits || !Self.openedAtLogin, !takeover.isUp {
            showWindow()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool
    {
        showWindow()
        return false
    }

    func applicationWillTerminate(_ notification: Notification)
    {
        model.saveTyped()
    }

    private static var openedAtLogin: Bool {
        NSAppleEventManager.shared().currentAppleEvent?
            .paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?
            .enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }

    // MARK: When to look

    private func watch()
    {
        let workspace = NSWorkspace.shared.notificationCenter
        on(workspace, NSWorkspace.didWakeNotification) { $0.woke() }
        on(workspace, NSWorkspace.screensDidWakeNotification) { $0.look() }
        on(workspace, NSWorkspace.sessionDidBecomeActiveNotification) { $0.woke() }
        on(DistributedNotificationCenter.default(), Notification.Name("com.apple.screenIsUnlocked")) { app in
            app.woke()
            // macOS can still say "locked" for a moment.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { app.look() }
        }
        on(.default, .NSCalendarDayChanged) { $0.look() }
        on(.default, .NSSystemClockDidChange) {
            $0.look()
            $0.remind()
        }
        on(.default, .NSSystemTimeZoneDidChange) {
            $0.look()
            $0.remind()
        }
        on(.default, NSApplication.didBecomeActiveNotification) {
            $0.look()
            // Back from System Settings, perhaps with notifications now allowed.
            $0.remind()
        }
        on(.default, NSApplication.didChangeScreenParametersNotification) {
            $0.takeover.fitScreens()
            $0.look()
        }
        // Another app came forward under the takeover: take the keyboard back, or Esc would go to it.
        on(workspace, NSWorkspace.didActivateApplicationNotification) {
            // Not from the lock screen or the Force Quit window, which belong to macOS.
            if $0.takeover.isUp, NSWorkspace.shared.frontmostApplication?.bundleIdentifier != "com.apple.loginwindow" {
                $0.look()
            }
        }
    }

    private func on(_ center: NotificationCenter, _ name: Notification.Name, _ act: @escaping @MainActor @Sendable (MacApp) -> Void)
    {
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self {
                    act(self)
                }
            }
        }
    }

    /// The machine was started, woken or unlocked. That moment is a fact, so it is written down.
    private func woke()
    {
        model.refresh()
        if model.settings.every {
            try? model.store?.wake(at: model.now.epoch)
        }
        look()
        remind()
    }

    private func remind()
    {
        if !Self.isTrial {
            Task { await reminders.match() }
        }
    }

    /// Behind the lock screen the takeover would take the keys meant for the password.
    private static var isLocked: Bool {
        (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    /// Puts the takeover up or takes it down to match the record, then sets the next look.
    private func look()
    {
        TimeZone.ReferenceType.resetSystemTimeZone()
        model.refresh()
        updateStatus()
        defer { setTimer() }
        // A failed read is not a finished list: whatever is up stays up, and "Not now" still closes it.
        guard let due = try? model.store?.isDue(now: Date(), timeZone: .current) else {
            return
        }
        if due {
            if !Self.isLocked {
                takeover.show()
            }
        } else if takeover.isUp {
            takeover.finish(slowly: model.openToday == 0)
        }
    }

    /// Wakes at the next set time or new day, and every 15 minutes in case something was missed.
    private func setTimer()
    {
        let now = model.now
        let next = Takeover.minutesToNext(model.settings, now: now.dayMinute) * 60 - now.epoch % 60
        // Strict, so App Nap can't hold it back.
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: .main)
        timer.schedule(wallDeadline: .now() + .seconds(max(1, min(next, 15 * 60))), leeway: .seconds(1))
        timer.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                self?.look()
                self?.remind()
            }
        }
        self.timer?.cancel()
        self.timer = timer
        timer.resume()
    }

    private func closeTakeover()
    {
        // If this can't be written the takeover still closes, and comes back at the next look (D7).
        try? model.store?.close(at: model.now.epoch)
        takeover.hide()
        updateStatus()
    }

    // MARK: Menu bar

    private func addStatusItem()
    {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(statusClicked)
        item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        statusItem = item
        updateStatus()
        track()
    }

    /// Redraws the menu bar mark whenever the count of open habits changes.
    private func track()
    {
        withObservationTracking {
            _ = model.items
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.updateStatus()
                self?.track()
            }
        }
    }

    private func updateStatus()
    {
        guard let button = statusItem?.button else {
            return
        }
        let open = model.openToday
        let label = open.map { $0 == 0 ? "Force, nothing left today" : "Force, \($0) left today" } ?? "Force"
        let count = open.flatMap { model.settings.pin && $0 > 0 ? "\($0)" : nil } ?? ""
        guard button.toolTip != label || button.title != count else {
            return
        }
        button.title = count
        button.imagePosition = count.isEmpty ? .imageOnly : .imageLeading
        button.toolTip = label
        button.image = NSImage(
            systemSymbolName: open == 0 ? "checkmark.circle.fill" : "circle",
            accessibilityDescription: label
        )
    }

    @objc private func statusClicked()
    {
        if NSApp.currentEvent?.type == .rightMouseDown || NSApp.currentEvent?.modifierFlags.contains(.control) == true {
            let menu = NSMenu()
            menu.addItem(withTitle: "Open the list", action: #selector(showWindow), keyEquivalent: "").target = self
            menu.addItem(withTitle: "Quit Force", action: #selector(NSApplication.terminate), keyEquivalent: "q")
            statusItem?.menu = menu
            statusItem?.button?.performClick(nil)
            statusItem?.menu = nil
        } else if let window, window.isKeyWindow {
            window.close()
        } else {
            showWindow()
        }
    }

    // MARK: Window

    @objc private func showWindow()
    {
        if window == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 440, height: 680),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.title = "Force"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.appearance = NSAppearance(named: .darkAqua)
            window.backgroundColor = NSColor(Ash.bg)
            window.contentMinSize = NSSize(width: 360, height: 360)
            window.isReleasedWhenClosed = false
            window.delegate = self
            let host = NSHostingView(rootView: RootView(model: model) { LoginSwitch() })
            // The person sizes the window. Without this the text box makes it as tall as the screen.
            host.sizingOptions = []
            window.contentView = host
            window.center()
            window.setFrameAutosaveName("list")
            self.window = window
        }
        model.goToToday()
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    /// Dropping the window gives its memory back while Force waits in the menu bar.
    func windowWillClose(_ notification: Notification)
    {
        window = nil
        model.saveTyped()
        if model.hasHabits {
            model.screen = .list
        }
    }

    /// Menu bar apps show no menus, but copy, paste, undo and quit still come from here.
    private static func menu() -> NSMenu
    {
        let app = NSMenu()
        app.addItem(withTitle: "Quit Force", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll), keyEquivalent: "a")
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
        window.addItem(withTitle: "Minimise", action: #selector(NSWindow.performMiniaturize), keyEquivalent: "m")
        let main = NSMenu()
        for menu in [app, edit, window] {
            let item = NSMenuItem()
            item.submenu = menu
            main.addItem(item)
        }
        return main
    }
}

/// The Mac needs no permission to cover the screen. It only has to be running, so this is the row.
private struct LoginSwitch: View
{
    @State private var isOn = SMAppService.mainApp.status == .enabled

    var body: some View {
        Toggle("Open when I log in", isOn: Binding {
            isOn
        } set: { on in
            do {
                if on {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                // Off in System Settings: only that page can turn it back on.
                SMAppService.openSystemSettingsLoginItems()
            }
            isOn = SMAppService.mainApp.status == .enabled
        })
    }
}
