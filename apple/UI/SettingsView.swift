import ForceCore
import SwiftUI

struct SettingsView<Permission: View>: View
{
    let model: ForceModel
    @ViewBuilder let permission: Permission
    /// The set times as they are being edited. A picker passes through every hour on the way to the
    /// right one, so they are saved when it has been still for a moment, or on the way out.
    @State private var drafts: [Draft] = []

    private struct Draft: Identifiable, Equatable
    {
        let id = UUID()
        var minute: Int
    }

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
                    row(dayStart)
                        .padding(.top, 20)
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
                guard saveTimes() else {
                    // Shows why, and what is really saved. The next press leaves.
                    showSaved()
                    return
                }
                model.message = nil
                model.screen = model.hasHabits ? .list : .edit
            }
            .buttonStyle(WideButton())
            .keyboardShortcut(.cancelAction)
            .padding(.vertical, 16)
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear(perform: showSaved)
        .onDisappear { saveTimes() }
        .task(id: drafts) {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled {
                saveTimes()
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

    // MARK: Set times

    private var times: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Set times")
                .foregroundStyle(Ash.ink2)
                .padding(.bottom, 4)
            ForEach($drafts) { $draft in
                HStack {
                    DatePicker("Takes over at", selection: time($draft.minute), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                    Spacer()
                    Button("Remove") {
                        drafts.removeAll { $0.id == draft.id }
                        saveTimes()
                    }
                    .buttonStyle(QuietButton())
                    .accessibilityLabel("Remove \(ListText.clock(draft.minute))")
                }
                .frame(minHeight: Face.target)
            }
            if drafts.count < Self.mostTimes {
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

    private func showSaved()
    {
        drafts = model.settings.times.map { Draft(minute: $0) }
    }

    /// True when there was nothing to save, or it was written.
    @discardableResult
    private func saveTimes() -> Bool
    {
        let times = Array(Set(drafts.map(\.minute))).sorted()
        return times == model.settings.times || model.change { $0.times = times }
    }

    /// Starts from 21:00 and steps back an hour until it finds a free one.
    private func addTime()
    {
        let taken = Set(drafts.map(\.minute))
        guard let free = (0 ..< 24).map({ (21 - $0 + 24) % 24 * 60 }).first(where: { !taken.contains($0) }) else {
            return
        }
        drafts.append(Draft(minute: free))
        saveTimes()
    }

    private var dayStart: some View {
        HStack {
            Text("New day starts at")
            Spacer()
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
