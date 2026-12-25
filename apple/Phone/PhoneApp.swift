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
            RootView(model: phone.model) {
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
                phone.look()
            }
            .task(id: phase) {
                guard phase == .active else {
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
    private(set) var isCovered = false
    private(set) var mayCover = AuthorizationCenter.shared.authorizationStatus == .approved

    init()
    {
        model.onChange = { [weak self] in self?.changed() }
        model.onFirstList = { [weak self] in self?.setCover(true) }
        look()
    }

    /// Force came to the front. The cover may have written "Not now" since the files were last read.
    func opened()
    {
        model.reopen()
        mayCover = AuthorizationCenter.shared.authorizationStatus == .approved
        if mayCover {
            Shield.schedule(model.settings)
        }
        look()
    }

    func look()
    {
        model.refresh()
        let due = Shield.match(model.store)
        if due, !isCovered {
            model.goToToday()
        }
        isCovered = due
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
            }
        }
    }

    private func changed()
    {
        if mayCover {
            Shield.schedule(model.settings)
        }
        guard isCovered, model.open == 0 else {
            look()
            return
        }
        // The last tick stays on screen for half a second. Taking it back in that time keeps the list up.
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            if isCovered, model.open == 0 {
                close()
            }
        }
    }

    func close()
    {
        try? model.store?.close(at: model.now.epoch)
        isCovered = false
        Shield.match(model.store)
    }

    func setCover(_ on: Bool)
    {
        Task {
            if on {
                try? await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            } else {
                await withCheckedContinuation { done in
                    AuthorizationCenter.shared.revokeAuthorization { _ in done.resume() }
                }
            }
            opened()
        }
    }
}
