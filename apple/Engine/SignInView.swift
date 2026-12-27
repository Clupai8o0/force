import ForceEngine
import SwiftUI

struct SignInView: View
{
    private final class Attempt
    {
        var number = 0
    }

    @Environment(\.dismiss) private var dismiss
    private let desk: Desk
    @State private var door: Door
    @State private var attempt: Attempt
    @State private var mail = ""
    @State private var code = ""
    @State private var sendingAnother = false

    init(server: Server, desk: Desk)
    {
        self.desk = desk
        let attempt = Attempt()
        _attempt = State(initialValue: attempt)
        _door = State(initialValue: Door(server) { Keys.signIn($0, attempt: attempt.number, desk: desk) })
    }

    var body: some View {
        EnginePage {
            Text(door.step == .terms ? "Before you sign in" : "Sign in")
                .font(Face.heading)
                .accessibilityAddTraits(.isHeader)
            Group {
                switch door.step {
                case .terms:
                    terms
                    Button("I agree") { door.agree() }
                        .buttonStyle(WideButton())
                case .mail:
                    TextField("Email address", text: $mail,
                        prompt: Text("Email address").foregroundStyle(Ash.ink3))
                        .textFieldStyle(.plain)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .privacySensitive()
                        .padding(.horizontal, 12)
                        .frame(minHeight: Face.target)
                        .background(Ash.bg2, in: RoundedRectangle(cornerRadius: 8))
                    Button(door.busy ? "One moment…" : "Send me a code") { door.send(mail) }
                        .buttonStyle(WideButton())
                    problem
                case .code:
                    Text(Self.sent)
                        .foregroundStyle(Ash.ink2)
                    TextField("Code", text: $code, prompt: Text("Code").foregroundStyle(Ash.ink3))
                        .textFieldStyle(.plain)
                        .textContentType(.oneTimeCode)
                        .keyboardType(.numberPad)
                        .privacySensitive()
                        .padding(.horizontal, 12)
                        .frame(minHeight: Face.target)
                        .background(Ash.bg2, in: RoundedRectangle(cornerRadius: 8))
                    Button(door.busy && !sendingAnother ? "One moment…" : "Sign in") {
                        if door.enter(code) != nil {
                            sendingAnother = false
                            attempt.number = Keys.beginSignIn()
                        }
                    }
                    .buttonStyle(WideButton())
                    if !sendingAnother {
                        problem
                    }
                    Button(door.busy && sendingAnother ? "One moment…" : "Send another") {
                        code = ""
                        sendingAnother = true
                        door.another()
                    }
                    .buttonStyle(QuietButton())
                    if sendingAnother {
                        problem
                    }
                    Button("Use another address") {
                        code = ""
                        sendingAnother = false
                        door.back()
                    }
                    .buttonStyle(QuietButton())
                case .done:
                    EmptyView()
                }
            }
            .disabled(door.busy)
        }
        .toolbar(.visible, for: .navigationBar)
        .onReceive(NotificationCenter.default.publisher(for: Keys.signedInChanged)) { _ in
            if !door.busy, signedIn {
                dismiss()
            }
        }
        .onChange(of: door.step) { _, step in
            // Each step takes the last one's button away, so VoiceOver is told what stands there now.
            switch step {
            case .terms: break
            case .mail: AccessibilityNotification.Announcement("Sign in").post()
            case .code: AccessibilityNotification.Announcement(Self.sent).post()
            case .done: dismiss()
            }
        }
        .onChange(of: door.problem) { _, problem in
            if let problem {
                AccessibilityNotification.Announcement(problem.words).post()
            }
        }
        .onChange(of: door.busy) { _, busy in
            if !busy, door.step != .done, signedIn {
                dismiss()
            }
        }
    }

    // An older tap's sign-in can land while this screen is open. One the server has ended doesn't count.
    private var signedIn: Bool {
        Keys.signedIn && !desk.signedOut
    }

    private static let sent = "If that address can sign in, a code is on its way. It works for 10 minutes."

    @ViewBuilder private var problem: some View {
        if let problem = door.problem {
            Text(problem.words)
                .foregroundStyle(Ash.ink2)
        }
    }

    private var terms: some View {
        Group {
            part("What is sent", "Your habit names, the days each was ticked or left open, and what you write to Force Engine. A habit's name can say something private, such as a medicine. Change it in Force first if you'd rather not send it.")
            part("Where it goes", "To Force's server, which runs at Cloudflare. From there to Anthropic, for Claude, or OpenAI, for GPT. They write the answer, and may keep what they are sent for a time under their own rules. If you buy asks, Apple sells them, and Force's server asks Apple about the purchase.")
            part("What is kept", "Force's server keeps a scrambled copy of your email address, that you are signed in, the day you agreed, and how many times you asked today. If you buy asks, it also keeps how many are left, when the month ends and the number of the subscription, locked. It doesn't keep your habits, what you write or the answers. Cloudflare sends you the code, so it sees your address. Its backups can hold what was deleted for up to 30 days.")
            part("Stopping", "You can sign out or delete the account in Settings, whenever you like. A subscription is stopped with Apple. After deleting, how many asks were left this month and a scrambled number of the subscription stay until the month ends, and a scrambled number of each pack stays for good, so nothing is counted twice.")
        }
    }

    private func part(_ name: String, _ words: String) -> some View
    {
        VStack(alignment: .leading, spacing: 4) {
            Text(name)
                .accessibilityAddTraits(.isHeader)
            Text(words)
                .foregroundStyle(Ash.ink2)
        }
    }
}
