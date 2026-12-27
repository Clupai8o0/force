import ForceCore
import ForceEngine
import StoreKit
import SwiftUI

struct EngineSettingsView: View
{
    let desk: Desk
    let till: Till?
    let showSent: () -> Void
    let signIn: () -> Void
    let buy: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var focused: Settings.ModelKey?
    @State private var names: [Settings.ModelKey: String] = [:]
    @State private var signedIn = false
    @State private var own = false
    @State private var deleting = false
    @State private var managing = false
    @State private var visible = false

    private var busy: Bool { Keys.account.busy }
    private var failed: Bool { Keys.account.failed }
    private var here: Bool { signedIn && !desk.signedOut && till?.signedOut != true }

    var body: some View {
        VStack(spacing: 0) {
            EnginePage {
                if Keys.server != nil {
                    signingIn
                }
                if here, let till {
                    asks(till)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Keys")
                        .font(Face.title)
                        .accessibilityAddTraits(.isHeader)
                    Text("Your own, from Anthropic or OpenAI. Kept on this phone, and never shown again.")
                        .foregroundStyle(Ash.ink2)
                }
                KeyBox(key: .claude, desk: desk) { own = Keys.own }
                KeyBox(key: .gpt, desk: desk) { own = Keys.own }
                VStack(alignment: .leading, spacing: 12) {
                    Text("AI models")
                        .font(Face.title)
                        .accessibilityAddTraits(.isHeader)
                    name("Claude", .claude)
                    name("GPT", .gpt)
                    if Keys.server != nil {
                        Text("These go with a key of your own.")
                            .foregroundStyle(Ash.ink2)
                    }
                    Text("claude-opus-5-6 needs your Anthropic account to keep what it is sent for 30 days. claude-opus-5-5 does not.")
                        .foregroundStyle(Ash.ink2)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("What leaves this phone")
                        .font(Face.title)
                        .accessibilityAddTraits(.isHeader)
                    Text(Keys.server == nil
                        ? "With a key saved, your habit names, the days each was ticked or left open, and what you write here go to Anthropic or OpenAI. Nothing else does."
                        : "Your habit names, the days each was ticked or left open, and what you write here. With a key of your own they go straight to Anthropic or OpenAI. Signed in, they go to Force's server, which passes them on to Anthropic or OpenAI and keeps none of them. With neither, nothing is sent.")
                        .foregroundStyle(Ash.ink2)
                    if Keys.server != nil {
                        Text("If you buy asks, the server is told the number of the purchase and asks Apple about it.")
                            .foregroundStyle(Ash.ink2)
                    }
                    Button("What is sent") {
                        saveNames()
                        showSent()
                    }
                    .buttonStyle(QuietButton())
                }
            }
            Button("Done") {
                saveNames()
                dismiss()
            }
            .buttonStyle(WideButton())
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .font(Face.body)
        .foregroundStyle(Ash.ink)
        .background(Ash.bg.ignoresSafeArea())
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            visible = true
            signedIn = Keys.signedIn
            own = Keys.own
            till?.refresh()
            for key in Settings.ModelKey.allCases {
                names[key] = ModelNames.read(key) ?? ""
            }
        }
        .onChange(of: focused) { old, _ in
            if let old {
                saveName(old)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: Keys.signedInChanged)) { _ in
            signedIn = Keys.signedIn
            deleting = false
        }
        .onChange(of: here) { _, here in
            // The question was about the sign-in that is gone. The next one is asked about again.
            if !here {
                deleting = false
            }
        }
        .onChange(of: failed, initial: true) { _, failed in
            if failed {
                AccessibilityNotification.Announcement("Couldn't reach Force's server.").post()
            }
        }
        .onChange(of: till?.failed) { _, failed in
            if visible, failed == true {
                AccessibilityNotification.Announcement("Couldn't reach Force's server.").post()
            }
        }
        .onChange(of: till?.paid) { _, paid in
            if visible, let paid {
                let words = AsksLeft.words(paid).joined(separator: " ")
                if !words.isEmpty {
                    AccessibilityNotification.Announcement(words).post()
                }
            }
        }
        // Leaving the app saves what was typed, as closing this screen does.
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                saveNames()
            }
        }
        .onDisappear {
            visible = false
            deleting = false
            Keys.account.failed = false
            // Today may have asked already, with the names as they were. That answer is gone now.
            if saveNames() {
                desk.front()
            }
        }
    }

    private var signingIn: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sign in")
                .font(Face.title)
                .accessibilityAddTraits(.isHeader)
            if here {
                Text("Signed in")
                    .foregroundStyle(Ash.ink2)
                if own {
                    Text("Your own key is used while one is saved.")
                        .foregroundStyle(Ash.ink2)
                }
                Button(busy && !Keys.account.deleting ? "One moment…" : "Sign out") { end(false) }
                    .buttonStyle(QuietButton())
                    .disabled(busy)
                if deleting {
                    Text(deleteWords)
                        .foregroundStyle(Ash.ink2)
                    Button(busy && Keys.account.deleting ? "One moment…" : "Delete it for good") { end(true) }
                        .buttonStyle(QuietButton())
                        .disabled(busy)
                } else {
                    Button(busy && Keys.account.deleting ? "One moment…" : "Delete account") { deleting = true }
                        .buttonStyle(QuietButton())
                        .disabled(busy)
                }
                if failed {
                    Text("Couldn't reach Force's server.")
                        .foregroundStyle(Ash.ink2)
                }
            } else {
                Text(signedIn ? "Force's server signed this phone out." : "Force's server asks Claude and GPT for you. You buy asks and need no key.")
                    .foregroundStyle(Ash.ink2)
                Button("Sign in") {
                    saveNames()
                    signIn()
                }
                .buttonStyle(WideButton())
            }
        }
    }

    private var deleteWords: String {
        var words = "This takes your account off Force's server and signs out every phone. Your list stays on this phone."
        if let paid = till?.paid {
            if !paid.free {
                if paid.until != nil {
                    words += " Your subscription goes on until you stop it with Apple."
                }
                if paid.pack > 0 {
                    words += " The \(paid.pack) \(paid.pack == 1 ? "ask left from packs is" : "asks left from packs are") lost."
                }
            }
        } else {
            words += " A subscription goes on until you stop it with Apple, and asks left from packs are lost."
        }
        return words
    }

    @ViewBuilder private func asks(_ till: Till) -> some View
    {
        if till.failed || till.paid?.free == false {
            VStack(alignment: .leading, spacing: 12) {
                Text("Asks")
                    .font(Face.title)
                    .foregroundStyle(Ash.ink)
                    .accessibilityAddTraits(.isHeader)
                if till.failed {
                    Text("Couldn't reach Force's server.")
                    Button("Try again") { till.refresh() }
                        .buttonStyle(QuietButton())
                        .disabled(till.busy)
                } else if let paid = till.paid {
                    AsksLeft(paid: paid)
                    Text("An ask is one question to Claude or GPT. Opening the app, a review and a talk each use one, and now and then more.")
                    if paid.monthSize > 0 || paid.packSize > 0 {
                        Button("Buy asks", action: buy)
                            .buttonStyle(QuietButton())
                    }
                    if paid.until != nil {
                        Button("Manage subscription") { managing = true }
                            .buttonStyle(QuietButton())
                    }
                }
            }
            .foregroundStyle(Ash.ink2)
            .manageSubscriptionsSheet(isPresented: $managing)
        }
    }

    private func end(_ deleting: Bool)
    {
        guard !busy else {
            return
        }
        Task {
            if let ended = await Keys.signOut(deleting, desk: desk) {
                if ended {
                    signedIn = Keys.signedIn
                    self.deleting = false
                }
            }
        }
    }

    private func name(_ label: String, _ key: Settings.ModelKey) -> some View
    {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
            TextField(label, text: Binding {
                names[key] ?? ""
            } set: { names[key] = $0 }, prompt: Text(key.shown).foregroundStyle(Ash.ink3))
                .textFieldStyle(.plain)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focused, equals: key)
                .onSubmit { saveName(key) }
                .padding(.horizontal, 12)
                .frame(minHeight: Face.target)
                .background(Ash.bg2, in: RoundedRectangle(cornerRadius: 8))
        }
    }

    /// Whether the name changed.
    @discardableResult private func saveName(_ key: Settings.ModelKey) -> Bool
    {
        let old = ModelNames.read(key) ?? ""
        let saved = ModelNames.save(names[key] ?? "", for: key, desk: desk)
        names[key] = saved
        return saved != old
    }

    @discardableResult private func saveNames() -> Bool
    {
        var changed = false
        for key in Settings.ModelKey.allCases where saveName(key) {
            changed = true
        }
        return changed
    }
}

private struct KeyBox: View
{
    let key: Settings.ModelKey
    let desk: Desk
    let changed: () -> Void
    @State private var typed = ""
    @State private var saved = false
    @State private var failed = false

    private var label: String {
        key == .claude ? "Claude key" : "GPT key"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
            if saved {
                HStack {
                    Text("Saved")
                        .foregroundStyle(Ash.ink2)
                    Spacer(minLength: 12)
                    Button("Remove") {
                        Keys.remove(key)
                        desk.forget()
                        saved = Keys.has(key)
                        changed()
                    }
                    .buttonStyle(QuietButton())
                }
            } else {
                SecureField(label, text: $typed)
                    .textFieldStyle(.plain)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .privacySensitive()
                    .padding(.horizontal, 12)
                    .frame(minHeight: Face.target)
                    .background(Ash.bg2, in: RoundedRectangle(cornerRadius: 8))
                Button("Save") {
                    // An empty box is not a key that failed to save.
                    guard !typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        return
                    }
                    if Keys.save(typed, for: key) {
                        typed = ""
                        failed = false
                        saved = true
                        desk.forget()
                        changed()
                    } else {
                        failed = true
                    }
                }
                .buttonStyle(WideButton())
                if failed {
                    Text("Couldn't save that key.")
                        .foregroundStyle(Ash.ink2)
                }
            }
        }
        .onAppear { saved = Keys.has(key) }
        .onDisappear { typed = "" }
    }
}
