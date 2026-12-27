import ForceEngine
import StoreKit
import SwiftUI

struct AsksLeft: View
{
    let paid: Server.Paid

    static func words(_ paid: Server.Paid) -> [String]
    {
        guard !paid.free else {
            return []
        }
        var words: [String] = []
        if let until = paid.until {
            let day = Date(timeIntervalSince1970: Double(until) / 1000).formatted(.dateTime.day().month(.wide))
            words.append("\(paid.month) \(paid.month == 1 ? "ask" : "asks") left until \(day).")
        }
        if paid.pack > 0 {
            words.append("\(paid.pack) \(paid.pack == 1 ? "ask" : "asks") left from packs.")
        }
        return words.isEmpty ? ["You have no asks."] : words
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Self.words(paid), id: \.self) { words in
                Text(words)
            }
        }
        .foregroundStyle(Ash.ink2)
    }
}

struct BuyingView: View
{
    let till: Till
    let desk: Desk
    @Environment(\.dismiss) private var dismiss
    @State private var signedIn = Keys.signedIn
    @State private var managing = false
    @State private var visible = false

    private let unreached = "Couldn't reach Force's server."

    private var here: Bool { signedIn && !till.signedOut && !desk.signedOut }

    var body: some View {
        EnginePage {
            Text("Buy asks")
                .font(Face.heading)
                .accessibilityAddTraits(.isHeader)
            if let paid = till.paid {
                AsksLeft(paid: paid)
            }
            Group {
                if let paid = till.paid, !paid.free {
                    if paid.monthSize > 0, let price = till.prices[.month] {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Every month")
                                .accessibilityAddTraits(.isHeader)
                            Text("\(paid.monthSize) asks each month for \(price). It goes on until you stop it with Apple. Asks left when a month ends are gone.")
                                .foregroundStyle(Ash.ink2)
                            if paid.until != nil {
                                Button("Manage subscription") { managing = true }
                                    .buttonStyle(QuietButton())
                            } else {
                                Button(till.action == .month ? "One moment…" : "Subscribe for \(price) a month") { till.buy(.month) }
                                    .buttonStyle(WideButton())
                            }
                            problem(.month)
                        }
                    }
                    if paid.packSize > 0, let price = till.prices[.pack] {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("A pack")
                                .accessibilityAddTraits(.isHeader)
                            Text("\(paid.packSize) more asks, once, for \(price). They are used after the month's and don't run out.")
                                .foregroundStyle(Ash.ink2)
                            Button(till.action == .pack ? "One moment…" : "Buy \(paid.packSize) asks for \(price)") { till.buy(.pack) }
                                .buttonStyle(WideButton())
                            problem(.pack)
                        }
                    }
                    if !offers(paid) {
                        if till.busy {
                            Text("One moment…")
                                .foregroundStyle(Ash.ink2)
                        } else {
                            Text("Couldn't reach the App Store.")
                                .foregroundStyle(Ash.ink2)
                            Button("Try again") { till.loadPrices() }
                                .buttonStyle(QuietButton())
                        }
                    }
                } else if till.failed {
                    VStack(alignment: .leading, spacing: 12) {
                        // The parts are gone, and what was bought may still be waiting to be counted.
                        Text(till.problemAt == .restore ? unreached : till.problem?.words ?? unreached)
                            .foregroundStyle(Ash.ink2)
                        Button("Try again") { till.refresh() }
                            .buttonStyle(QuietButton())
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    Button(till.action == .restore ? "One moment…" : "Restore purchases") { till.restore() }
                        .buttonStyle(QuietButton())
                    problem(.restore)
                }
            }
            .disabled(till.busy)
        }
        .toolbar(.visible, for: .navigationBar)
        .manageSubscriptionsSheet(isPresented: $managing)
        .onAppear {
            visible = true
            till.opened()
            till.loadPrices()
        }
        .onDisappear { visible = false }
        .onReceive(NotificationCenter.default.publisher(for: Keys.signedInChanged)) { _ in
            signedIn = Keys.signedIn
        }
        .onChange(of: here, initial: true) { _, here in
            if !here {
                dismiss()
            }
        }
        .onChange(of: till.problem) { _, problem in
            if visible, let problem {
                AccessibilityNotification.Announcement(problem.words).post()
            }
        }
        .onChange(of: till.counted) { _, _ in
            if visible, let paid = till.paid {
                AccessibilityNotification.Announcement(AsksLeft.words(paid).joined(separator: " ")).post()
            }
        }
    }

    private func offers(_ paid: Server.Paid) -> Bool
    {
        (paid.monthSize > 0 && till.prices[.month] != nil) || (paid.packSize > 0 && till.prices[.pack] != nil)
    }

    @ViewBuilder private func problem(_ action: Till.Action) -> some View
    {
        if till.problemAt == action, let problem = till.problem {
            Text(problem.words)
                .foregroundStyle(Ash.ink2)
        }
    }
}
