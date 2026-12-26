import ForceCore
import ManagedSettings
import ManagedSettingsUI
import UIKit

/// The words and colours iOS draws over another app. This is all it lets Force choose.
final class ShieldScreen: ShieldConfigurationDataSource
{
    private var screen: ShieldConfiguration {
        let store = try? Store(folder: Shield.folder)
        return ShieldConfiguration(
            backgroundColor: Self.bg,
            icon: UIImage(systemName: "circle")?.withTintColor(Self.ink3, renderingMode: .alwaysOriginal),
            title: ShieldConfiguration.Label(text: Self.title(store), color: Self.ink),
            subtitle: ShieldConfiguration.Label(text: store?.goal ?? "Tick them off, or carry on.", color: Self.ink2),
            primaryButtonLabel: ShieldConfiguration.Label(text: "Open the list", color: Self.bg),
            primaryButtonBackgroundColor: Self.ink,
            secondaryButtonLabel: ShieldConfiguration.Label(text: "Not now", color: Self.ink)
        )
    }

    private static func title(_ store: Store?) -> String
    {
        guard let store else {
            return "Your list is open"
        }
        let now = Moment(Date(), timeZone: .current, dayStart: store.settings.dayStart)
        guard let items = try? store.items(on: now.day) else {
            return "Your list is open"
        }
        return "\(items.count { !$0.done }) left today"
    }

    // Ash (D19), as in UI/Ash.swift. This screen can't use SwiftUI.
    private static let bg = UIColor(red: 0x10 / 255, green: 0x11 / 255, blue: 0x12 / 255, alpha: 1)
    private static let ink = UIColor(red: 0xED / 255, green: 0xEA / 255, blue: 0xE4 / 255, alpha: 1)
    private static let ink2 = UIColor(red: 0xA8 / 255, green: 0xAE / 255, blue: 0xB3 / 255, alpha: 1)
    private static let ink3 = UIColor(red: 0x7E / 255, green: 0x85 / 255, blue: 0x8B / 255, alpha: 1)

    override func configuration(shielding application: Application) -> ShieldConfiguration
    {
        screen
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration
    {
        screen
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration
    {
        screen
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration
    {
        screen
    }
}
