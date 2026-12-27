import SwiftUI

/// The Ash palette (D19). There is no accent here on purpose: the checklist never uses it.
enum Ash
{
    static let bg = Color(red: 0x10 / 255, green: 0x11 / 255, blue: 0x12 / 255)
    static let bg2 = Color(red: 0x19 / 255, green: 0x1B / 255, blue: 0x1D / 255)
    static let ink = Color(red: 0xED / 255, green: 0xEA / 255, blue: 0xE4 / 255)
    static let ink2 = Color(red: 0xA8 / 255, green: 0xAE / 255, blue: 0xB3 / 255)
    static let ink3 = Color(red: 0x7E / 255, green: 0x85 / 255, blue: 0x8B / 255)
}

/// Sizes from D17. The iPhone styles follow the system text size; the Mac has no such setting.
enum Face
{
    #if os(macOS)
    static let heading = Font.system(size: 32, weight: .semibold)
    static let title = Font.system(size: 24, weight: .semibold)
    static let body = Font.system(size: 17)
    static let small = Font.system(size: 15)
    static let target: CGFloat = 38
    #else
    static let heading = Font.largeTitle.weight(.semibold)
    static let title = Font.title2.weight(.semibold)
    static let body = Font.body
    static let small = Font.subheadline
    static let target: CGFloat = 48
    #endif
}

/// A quiet text button. Dims while pressed so a tap always gets an answer.
struct QuietButton: ButtonStyle
{
    func makeBody(configuration: Configuration) -> some View
    {
        configuration.label
            .font(Face.body)
            .foregroundStyle(Ash.ink2)
            .frame(minWidth: Face.target, minHeight: Face.target)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// The one button that ends a screen: "Not now", "Save".
struct WideButton: ButtonStyle
{
    var filled = false

    func makeBody(configuration: Configuration) -> some View
    {
        configuration.label
            .font(Face.body.weight(.medium))
            .foregroundStyle(filled ? Ash.bg : Ash.ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(filled ? Ash.ink : Ash.bg2, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
