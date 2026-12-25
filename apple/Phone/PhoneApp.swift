import FamilyControls
import ForceCore
import SwiftUI

@main
struct PhoneApp: App
{
    @State private var phone = Phone()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView(model: phone.model, allow: phone.cantCover ? { phone.setCover(true) } : nil) {
                Toggle("Let Force cover other apps", isOn: Binding {
                    phone.mayCover
                } set: { on in
                    phone.setCover(on)
                })
            }
            .accessibilityHidden(phone.isCovered)
            .overlay {
                if phone.isCovered {
                    ListView(model: phone.model, notNow: phone.close)
                        .padding(.top, 20)
                        .background(Ash.bg)
                        .preferredColorScheme(.dark)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                phone.opened()
            }
            .onReceive(AuthorizationCenter.shared.$authorizationStatus) { status in
                phone.allowed(status)
            }
            .task(id: phase) {
                guard phase == .active else {
                    phone.model.saveTimes()
                    return
                }
                phone.opened()
                await phone.watch()
            }
        }
    }
}

/// The app's side of the takeover: the same list, the same "Not now", and the cover over other apps
/// kept in step with it.
@Observable
final class Phone
{
    let model = ForceModel(folder: Shield.folder)
    @ObservationIgnored private lazy var reminders = Reminders(model: model)
    private(set) var isCovered = false
    private(set) var mayCover = AuthorizationCenter.shared.authorizationStatus == .approved

    /// iOS can say "not allowed" for a moment after launch. The row of D33 waits for that to pass.
    private var isSettled = false

    /// A takeover is asked for and iOS has not been told to allow it. The list says so (D33).
    var cantCover: Bool {
        isSettled && !mayCover && (model.settings.first || !model.settings.times.isEmpty)
    }

    init()
    {
        model.onChange = { [weak self] in self?.changed() }
        model.onFirstList = { [weak self] in self?.setCover(true) }
        reminders.onDone = { [weak self] id, day in await self?.tick(id, day) }
        TickIntent.tick = { [weak self] id, day in await self?.tick(id, day) }
        look()
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            self?.isSettled = true
        }
    }

    /// Force came to the front. The cover may have written "Not now" since the files were last read.
    func opened()
    {
        model.reopen()
        allowed(AuthorizationCenter.shared.authorizationStatus)
        look()
        Task { await tell() }
    }

    /// From a reminder or the Lock Screen, perhaps with Force asleep since before the last "Not now", so
    /// the files are read again first.
    private func tick(_ id: String, _ day: String) async
    {
        model.reopen()
        model.tick(id, on: day)
        // The last tick lifts the cover now: iOS may put Force back to sleep before half a second is up.
        look()
        await tell()
    }

    /// Brings the reminders and the Lock Screen up to date.
    private func tell() async
    {
        await reminders.match()
        await LiveList.match(model, isInFront: UIApplication.shared.applicationState == .active)
    }

    func look()
    {
        model.refresh()
        guard let due = Shield.match(model.store) else {
            return
        }
        if due, !isCovered {
            model.goToToday()
            // Or the keyboard would go on typing into the list under the cover.
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        } else if !due, isCovered, model.openToday == 0 {
            // Force was put away inside the half second after the last tick.
            close()
        }
        isCovered = due
    }

    /// iOS can take a moment after launch to say what it allows.
    func allowed(_ status: AuthorizationStatus)
    {
        mayCover = status == .approved
        if mayCover {
            Shield.schedule(model.settings)
        }
    }

    /// While Force is in front, looks again at each set time and every 15 minutes.
    func watch() async
    {
        while !Task.isCancelled {
            let now = model.now
            let next = Takeover.minutesToNext(model.settings, now: now.dayMinute) * 60 - now.epoch % 60
            try? await Task.sleep(for: .seconds(max(1, min(next, 15 * 60))))
            if !Task.isCancelled {
                look()
                await tell()
            }
        }
    }

    private func changed()
    {
        if mayCover {
            Shield.schedule(model.settings)
        }
        Task { await tell() }
        guard isCovered, model.openToday == 0 else {
            look()
            return
        }
        // The last tick stays on screen for half a second. Taking it back in that time keeps the list up.
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            if isCovered, model.openToday == 0 {
                close()
            }
        }
    }

    func close()
    {
        try? model.store?.close(at: model.now.epoch)
        isCovered = false
        // Down even if that could not be written: "Not now" always works (D7).
        Shield.lower()
    }

    func setCover(_ on: Bool)
    {
        // Switched off and on again, iOS may still list the old wake-ups without running them.
        Shield.unschedule()
        Task {
            if on {
                try? await AuthorizationCenter.shared.requestAuthorization(for: .individual)
                // One question at a time.
                await reminders.ask()
            } else {
                await withCheckedContinuation { done in
                    AuthorizationCenter.shared.revokeAuthorization { @Sendable _ in done.resume() }
                }
            }
            opened()
        }
    }
}
