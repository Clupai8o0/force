import ForceEngine
import SwiftUI

@main
struct EngineApp: App
{
    @State private var desk: Desk
    @State private var till: Till?
    private let shop: Shop?
    @Environment(\.scenePhase) private var scenePhase

    init()
    {
        let desk = Desk(read: Reading.list, models: Keys.models)
        _desk = State(initialValue: desk)
        if let server = Keys.server {
            let shop = Shop()
            self.shop = shop
            _till = State(initialValue: Till(server, store: shop.store, token: { Keys.token }, available: {
                // With the app away nobody is looking. Coming back asks how it stands again, and this with it.
                if UIApplication.shared.applicationState == .active {
                    desk.paid()
                }
            }))
        } else {
            shop = nil
            _till = State(initialValue: nil)
        }
    }

    var body: some Scene {
        WindowGroup {
            EngineRoot(desk: desk, till: till)
                .preferredColorScheme(.dark)
                .background(Ash.bg.ignoresSafeArea())
                .task {
                    if let shop, let till {
                        await shop.listen(till)
                    }
                }
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active {
                        till?.refresh()
                        desk.front()
                    } else if phase == .background {
                        desk.away()
                        Hold.keep(desk)
                    }
                }
        }
    }
}

/// Time for an ask to land after the app leaves the front. Cut short, it fails as a model that is down,
/// and the desk then asks nobody else.
enum Hold
{
    private static var task = UIBackgroundTaskIdentifier.invalid

    static func keep(_ desk: Desk)
    {
        guard desk.busy, task == .invalid else {
            return
        }
        task = UIApplication.shared.beginBackgroundTask { end() }
        Task {
            while desk.busy, task != .invalid {
                try? await Task.sleep(for: .milliseconds(250))
            }
            end()
        }
    }

    private static func end()
    {
        guard task != .invalid else {
            return
        }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}

enum EngineScreen: Hashable
{
    case review(Int), settings, sent, signIn, buying
}

private struct EngineRoot: View
{
    let desk: Desk
    let till: Till?
    @Environment(\.scenePhase) private var scenePhase
    @State private var path: [EngineScreen] = []

    var body: some View {
        NavigationStack(path: $path) {
            TodayView(desk: desk) { screen in
                // Only this tap opens a review. With no list to read then, Today says why.
                if case .review(let span) = screen {
                    desk.open(span)
                    guard desk.review(span) != nil else {
                        return
                    }
                }
                path.append(screen)
            }
                .navigationDestination(for: EngineScreen.self) { screen in
                    switch screen {
                    case .review(let span):
                        ReviewView(desk: desk, span: span)
                    case .settings:
                        EngineSettingsView(desk: desk, till: till, showSent: { path.append(.sent) },
                            signIn: { path.append(.signIn) }, buy: { path.append(.buying) })
                    case .sent:
                        SentView(desk: desk)
                    case .signIn:
                        if let server = Keys.server {
                            SignInView(server: server, desk: desk)
                        }
                    case .buying:
                        if let till {
                            BuyingView(till: till, desk: desk)
                        }
                    }
                }
        }
        .tint(Ash.ink2)
        .onAppear { desk.front() }
        .onReceive(NotificationCenter.default.publisher(for: Keys.signedInChanged)) { _ in
            till?.accountChanged()
            if path.isEmpty, scenePhase == .active {
                desk.front()
            }
        }
        .onChange(of: Keys.account.failed) { _, failed in
            if failed, path.isEmpty, scenePhase == .active {
                AccessibilityNotification.Announcement("Couldn't reach Force's server.").post()
            }
        }
        .onChange(of: path) { old, new in
            if !old.isEmpty, new.isEmpty {
                desk.front()
            }
        }
    }
}

/// The same page width, space and colours as Force's edit and settings screens.
struct EnginePage<Content: View>: View
{
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                content
            }
            .font(Face.body)
            .foregroundStyle(Ash.ink)
            .frame(maxWidth: 560, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        // Not .scrollBounceBehavior(.basedOnSize): it measures without the keyboard, and what is under it can't be reached.
        .scrollDismissesKeyboard(.interactively)
        .background(Ash.bg.ignoresSafeArea())
        .toolbarBackground(Ash.bg, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }
}

struct EngineAnswer: View
{
    let answer: Answer
    let ask: Ask
    var again: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let text = answer.text {
                Text(text)
                    .font(ask == .line ? .title3 : Face.body)
                    .foregroundStyle(Ash.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if answer.from == "model" {
                if let by = answer.by {
                    Text(by == "claude" ? "Claude" : (by == "gpt" ? "GPT" : by))
                        .font(Face.small)
                        .foregroundStyle(Ash.ink3)
                }
            } else if let note = Notes.words(ask, why: answer.why, server: Keys.server != nil) {
                Text(note)
                    .font(Face.small)
                    .foregroundStyle(Ash.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                if ask != .talk, Keys.any, let again {
                    Button("Ask again", action: again)
                        .buttonStyle(QuietButton())
                }
            }
        }
    }
}
