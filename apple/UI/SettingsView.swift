import ForceCore
import SwiftUI

struct SettingsView<Permission: View>: View
{
    let model: ForceModel
    @ViewBuilder let permission: Permission

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("When it takes over")
                        .font(Face.title)
                        .foregroundStyle(Ash.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("Only while something on today's list is still open.")
                        .foregroundStyle(Ash.ink2)
                        .padding(.top, 4)
                        .padding(.bottom, 20)
                    row(Toggle("First time I use it each day", isOn: bind(\.first)))
                    #if os(macOS)
                    row(Toggle("Every time I start or unlock it", isOn: bind(\.every)))
                    #endif
                    times
                        .padding(.top, 20)
                    notifications
                        .padding(.top, 20)
                    row(Toggle("Say what I left open last time", isOn: bind(\.nudge)))
                        .padding(.top, 20)
                    row(dayStart)
                    #if os(macOS)
                    models
                        .padding(.top, 20)
                    #endif
                    row(permission)
                        .padding(.top, 20)
                    if let message = model.message {
                        Text(message)
                            .foregroundStyle(Ash.ink)
                            .padding(.top, 12)
                    }
                }
                .font(Face.body)
                .foregroundStyle(Ash.ink)
                .tint(Ash.ink3)
                #if os(macOS)
                .toggleStyle(WideToggle())
                #endif
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            Button("Done") {
                // When it couldn't, this shows why and what is really saved. The next press leaves.
                if model.saveTyped() {
                    model.message = nil
                    model.goHome()
                }
            }
            .buttonStyle(WideButton())
            .keyboardShortcut(.cancelAction)
            .padding(.vertical, 16)
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            model.showSavedTimes()
            model.showSavedNames()
        }
        .task(id: model.drafts) {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled {
                model.saveTimes()
            }
        }
        .task(id: model.names) {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled {
                model.saveNames()
            }
        }
    }

    private func row(_ content: some View) -> some View
    {
        content.frame(maxWidth: .infinity, minHeight: Face.target, alignment: .leading)
    }

    private func bind(_ key: WritableKeyPath<Settings, Bool>) -> Binding<Bool>
    {
        Binding {
            model.settings[keyPath: key]
        } set: { value in
            model.change { $0[keyPath: key] = value }
        }
    }

    // MARK: Notifications

    private var notifications: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Notifications")
                .foregroundStyle(Ash.ink2)
                .padding(.bottom, 4)
            row(Toggle("Remind me at each habit's time", isOn: bind(\.remind)))
            if model.remindersBlocked {
                Button("Allow notifications", action: model.allowReminders)
                    .buttonStyle(QuietButton())
            }
            #if os(macOS)
            row(Toggle("Show how many are left in the menu bar", isOn: bind(\.pin)))
            #else
            row(Toggle("Keep the list on my Lock Screen", isOn: bind(\.pin)))
            #endif
        }
    }

    // MARK: Set times

    private var times: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 0) {
            Text("Set times")
                .foregroundStyle(Ash.ink2)
                .padding(.bottom, 4)
            ForEach($model.drafts) { $draft in
                HStack {
                    DatePicker("Takes over at", selection: time($draft.minute), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                    Spacer()
                    Button("Remove") {
                        model.drafts.removeAll { $0.id == draft.id }
                        model.saveTimes()
                    }
                    .buttonStyle(QuietButton())
                    .accessibilityLabel("Remove \(ListText.clock(draft.minute))")
                }
                .frame(minHeight: Face.target)
            }
            if model.drafts.count < Self.mostTimes {
                Button("Add a time", action: addTime)
                    .buttonStyle(QuietButton())
            }
        }
    }

    /// An iPhone app may ask to be woken at 20 times a day, and the new day needs one of them.
    #if os(iOS)
    private static var mostTimes: Int { 19 }
    #else
    private static var mostTimes: Int { 24 }
    #endif

    private func time(_ minute: Binding<Int>) -> Binding<Date>
    {
        let calendar = Calendar.current
        return Binding {
            calendar.date(bySettingHour: minute.wrappedValue / 60, minute: minute.wrappedValue % 60, second: 0, of: Date())
                ?? Date()
        } set: { date in
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            minute.wrappedValue = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        }
    }

    /// Starts from 21:00 and steps back an hour until it finds a free one.
    private func addTime()
    {
        let taken = Set(model.drafts.map(\.minute))
        guard let free = (0 ..< 24).map({ (21 - $0 + 24) % 24 * 60 }).first(where: { !taken.contains($0) }) else {
            return
        }
        // Not saved yet, or it could take over before the right time has been picked.
        model.drafts.append(ForceModel.DraftTime(minute: free))
    }

    // MARK: AI models

    #if os(macOS)
    /// The names `./force engine` asks for (D42). The app only saves them: it asks no model itself.
    private var models: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("AI models")
                .foregroundStyle(Ash.ink2)
                .padding(.bottom, 4)
            Text("For ./force engine. A name here wins over engine.env.")
                .font(Face.small)
                .foregroundStyle(Ash.ink2)
                .padding(.bottom, 8)
            name("Claude", .claude)
            name("GPT", .gpt)
        }
    }

    private func name(_ label: String, _ key: Settings.ModelKey) -> some View
    {
        HStack {
            // As wide as the longer of the two, so a narrow window keeps the boxes in line.
            Text(label)
                .fixedSize()
                .frame(minWidth: 64, alignment: .leading)
            Spacer()
            TextField(label, text: Binding {
                model.names[key] ?? ""
            } set: { typed in
                model.names[key] = typed
            }, prompt: Text(key.shown).foregroundStyle(Ash.ink2))
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .labelsHidden()
                .onSubmit {
                    model.saveNames()
                }
                .padding(.horizontal, 10)
                .frame(maxWidth: 280, minHeight: 30)
                .background(Ash.bg2, in: RoundedRectangle(cornerRadius: 6))
        }
        .frame(minHeight: Face.target)
    }
    #endif

    private var dayStart: some View {
        // Side by side, the largest text would break in the middle of a word.
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout())
        return layout {
            Text("New day starts at")
                .frame(maxWidth: .infinity, alignment: .leading)
            Picker("New day starts at", selection: Binding {
                model.settings.dayStart / 60
            } set: { hour in
                model.change { $0.dayStart = hour * 60 }
            }) {
                ForEach(0 ..< 12, id: \.self) { hour in
                    Text(ListText.clock(hour * 60)).tag(hour)
                }
            }
            .labelsHidden()
            .fixedSize()
        }
    }
}

#if os(macOS)
/// The Mac puts a switch beside its label. This puts it at the right edge, like the times above it.
private struct WideToggle: ToggleStyle
{
    func makeBody(configuration: Configuration) -> some View
    {
        HStack {
            configuration.label
            Spacer()
            Toggle("", isOn: configuration.$isOn)
                .toggleStyle(.switch)
                .labelsHidden()
        }
        .accessibilityElement(children: .combine)
    }
}
#endif
