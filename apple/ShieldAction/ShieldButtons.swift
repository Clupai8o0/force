import ForceCore
import Foundation
import ManagedSettings

/// The two buttons on the cover.
final class ShieldButtons: ShieldActionDelegate
{
    private func press(_ action: ShieldAction) -> ShieldActionResponse
    {
        guard action == .secondaryButtonPressed else {
            return .openParentalControlsApp
        }
        if let store = try? Store(folder: Shield.folder) {
            try? store.close(at: Int(Date().timeIntervalSince1970))
        }
        // Down even if that could not be written: "Not now" always works (D7).
        ManagedSettingsStore().shield.applicationCategories = nil
        return .none
    }

    override func handle(
        action: ShieldAction,
        for application: ApplicationToken,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    )
    {
        completionHandler(press(action))
    }

    override func handle(
        action: ShieldAction,
        for category: ActivityCategoryToken,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    )
    {
        completionHandler(press(action))
    }

    override func handle(
        action: ShieldAction,
        for webDomain: WebDomainToken,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    )
    {
        completionHandler(press(action))
    }
}
