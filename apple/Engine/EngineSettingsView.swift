import ForceCore
import ForceEngine
import SwiftUI

struct EngineSettingsView: View
{
    let desk: Desk
    let showSent: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var focused: Settings.ModelKey?
    @State private var names: [Settings.ModelKey: String] = [:]

    var body: some View {
        VStack(spacing: 0) {
            EnginePage {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Keys")
                        .font(Face.title)
                        .accessibilityAddTraits(.isHeader)
                    Text("Your own, from Anthropic or OpenAI. Kept on this phone, and never shown again.")
                        .foregroundStyle(Ash.ink2)
                }
                KeyBox(key: .claude, desk: desk)
                KeyBox(key: .gpt, desk: desk)
                VStack(alignment: .leading, spacing: 12) {
                    Text("AI models")
                        .font(Face.title)
                        .accessibilityAddTraits(.isHeader)
                    name("Claude", .claude)
                    name("GPT", .gpt)
                    Text("claude-opus-5-6 needs your Anthropic account to keep what it is sent for 30 days. claude-opus-5-5 does not.")
                        .foregroundStyle(Ash.ink2)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("What leaves this phone")
                        .font(Face.title)
                        .accessibilityAddTraits(.isHeader)
                    Text("With a key saved, your habit names, the days each was ticked or left open, and what you write here go to Anthropic or OpenAI. Nothing else does.")
                        .foregroundStyle(Ash.ink2)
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
            for key in Settings.ModelKey.allCases {
                names[key] = ModelNames.read(key) ?? ""
            }
        }
        .onChange(of: focused) { old, _ in
            if let old {
                saveName(old)
            }
        }
        // Leaving the app saves what was typed, as closing this screen does.
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                saveNames()
            }
        }
        .onDisappear {
            // Today may have asked already, with the names as they were. That answer is gone now.
            if saveNames() {
                desk.front()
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
