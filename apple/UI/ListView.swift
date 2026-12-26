import ForceCore
import SwiftUI

/// Today's list. The app and the takeover are the same view; the takeover has one button and no way
/// to wander off.
struct ListView: View
{
    let model: ForceModel
    /// Set in the takeover. Closes it in one tap (D7).
    var notNow: (() -> Void)?
    /// Set on a phone while Force may not cover other apps. Asks for the permission (D33).
    var allow: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var textSize
    #if os(macOS)
    @State private var cursor: String?
    @FocusState private var focused: Bool
    #endif

    private var timed: [Item] {
        model.items.filter { $0.habit.minute != nil }
    }

    private var untimed: [Item] {
        model.items.filter { $0.habit.minute == nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading
                .padding(.bottom, hasNotes ? 10 : 20)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    notes
                    ForEach(timed, content: row)
                    if !timed.isEmpty, !untimed.isEmpty {
                        Color.clear.frame(height: 20)
                    }
                    ForEach(untimed, content: row)
                    if model.items.isEmpty, model.isRead {
                        Text("Nothing on the list for \(model.weekday).")
                            .font(Face.body)
                            .foregroundStyle(Ash.ink2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            footer
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        #if os(macOS)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .onKeyPress(.downArrow) { step(1) }
        .onKeyPress(.upArrow) { step(-1) }
        .onKeyPress(.space, phases: .down) { _ in tickCursor() }
        #else
        .sensoryFeedback(.impact(weight: .light), trigger: model.open)
        #endif
    }

    // MARK: Heading

    private var heading: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(model.weekday)
                    .font(Face.heading)
                    .foregroundStyle(Ash.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if !model.items.isEmpty {
                    Text("\(model.items.count - model.open) of \(model.items.count)")
                        .font(Face.body.monospacedDigit())
                        .foregroundStyle(Ash.ink2)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(model.dateLine)
                    .font(Face.body)
                    .foregroundStyle(Ash.ink2)
                Spacer(minLength: 12)
                if notNow == nil {
                    if model.day > model.firstDay {
                        arrow("‹", "Previous day", by: -1)
                    }
                    if model.day < model.today {
                        arrow("›", "Next day", by: 1)
                    }
                }
            }
        }
    }

    private var mayAsk: Bool {
        notNow == nil && allow != nil
    }

    private var hasNotes: Bool {
        model.goal != nil || model.leftOpenLine != nil || mayAsk
    }

    /// What was left open last time (D32), and the way to let Force cover other apps (D33). They scroll
    /// with the list, so at a large text size they can't push it off the screen.
    @ViewBuilder private var notes: some View {
        if let goal = model.goal {
            Text(goal)
                .font(Face.body)
                .foregroundStyle(Ash.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 20)
        }
        if let line = model.leftOpenLine {
            Text(line)
                .font(Face.body)
                .foregroundStyle(Ash.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, mayAsk ? 6 : 20)
        }
        if mayAsk, let allow {
            Button(action: allow) {
                Text("Force can't cover other apps yet. \(Text("Turn it on").foregroundStyle(Ash.ink2))")
                    .font(Face.body)
                    .foregroundStyle(Ash.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: Face.target, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.bottom, 12)
        }
    }

    /// As easy to hit as any other button, without making the date line taller.
    private func arrow(_ symbol: String, _ label: String, by days: Int) -> some View
    {
        Button {
            model.move(by: days)
        } label: {
            Text(symbol).font(Face.title)
        }
        .buttonStyle(QuietButton())
        .padding(.vertical, -12)
        .accessibilityLabel(label)
    }

    // MARK: Rows

    private func row(_ item: Item) -> some View
    {
        Button {
            model.toggle(item)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                TickMark(done: item.done)
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 6 }
                nameAndTime {
                    if let why = item.habit.why {
                        VStack(alignment: .leading, spacing: 2) {
                            name(item)
                            Text(why)
                                .font(Face.small)
                                .foregroundStyle(item.done ? Ash.ink3 : Ash.ink2)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        name(item)
                    }
                    if model.showsWeek, notNow == nil {
                        WeekMarks(marks: model.week(for: item.habit))
                    } else if let minute = item.habit.minute {
                        Text(ListText.clock(minute))
                            .font(Face.small.monospacedDigit())
                            .foregroundStyle(Ash.ink2)
                    }
                }
            }
            .padding(.vertical, 8)
            .frame(minHeight: Face.target)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowButton(lit: isLit(item)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(item))
        .accessibilityValue(item.done ? "Done" : "Not done")
        .accessibilityAddTraits(.isToggle)
        .accessibilityAction { model.toggle(item) }
    }

    private func name(_ item: Item) -> some View
    {
        Text(item.habit.name)
            .font(Face.body)
            .foregroundStyle(item.done ? Ash.ink3 : Ash.ink)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Side by side, or the time under the name when the text is so large that short words would break.
    private var nameAndTime: AnyLayout {
        textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
    }

    private func spoken(_ item: Item) -> String
    {
        var text = item.habit.name
        if let why = item.habit.why {
            text += ", \(why)"
        }
        if let minute = item.habit.minute {
            text += ", \(ListText.clock(minute))"
        }
        if model.showsWeek, notNow == nil {
            let marks = model.week(for: item.habit)
            text += ", done \(marks.count { $0 == .done }) of the last 7 days"
        }
        return text
    }

    private func isLit(_ item: Item) -> Bool
    {
        #if os(macOS)
        item.id == cursor
        #else
        false
        #endif
    }

    // MARK: Footer

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let message = model.message {
                Text(message)
                    .font(Face.body)
                    .foregroundStyle(Ash.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let notNow {
                Button("Not now", action: notNow)
                    .buttonStyle(WideButton())
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 24) { links }
                    VStack(alignment: .leading, spacing: 0) { links }
                }
                .buttonStyle(QuietButton())
            }
        }
        .padding(.top, 12)
        .padding(.bottom, 16)
    }

    @ViewBuilder private var links: some View {
        if !model.items.isEmpty {
            Button(model.showsWeek ? "Show times" : "Last 7 days") { model.showsWeek.toggle() }
        }
        Button("Edit list") { model.screen = .edit }
            .disabled(model.store == nil)
        Button("Settings") { model.screen = .settings }
            .disabled(model.store == nil)
    }

    // MARK: Keys

    #if os(macOS)
    private func step(_ count: Int) -> KeyPress.Result
    {
        let ids = (timed + untimed).map(\.id)
        guard !ids.isEmpty else {
            return .ignored
        }
        let index = cursor.flatMap { ids.firstIndex(of: $0) }
        let next = index.map { $0 + count } ?? (count > 0 ? 0 : ids.count - 1)
        cursor = ids[min(max(next, 0), ids.count - 1)]
        return .handled
    }

    private func tickCursor() -> KeyPress.Result
    {
        guard let item = model.items.first(where: { $0.id == cursor }) else {
            return .ignored
        }
        model.toggle(item)
        return .handled
    }
    #endif
}

private struct RowButton: ButtonStyle
{
    let lit: Bool

    func makeBody(configuration: Configuration) -> some View
    {
        configuration.label
            .background {
                if lit || configuration.isPressed {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Ash.bg2)
                        .padding(.horizontal, -10)
                }
            }
    }
}

private struct TickMark: View
{
    let done: Bool

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(Ash.ink3, lineWidth: 1.5)
            Circle()
                .fill(Ash.ink)
                .overlay {
                    Tick()
                        .stroke(Ash.bg, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
                .opacity(done ? 1 : 0)
        }
        .frame(width: 22, height: 22)
        .animation(.easeOut(duration: 0.12), value: done)
    }
}

private nonisolated struct Tick: Shape
{
    func path(in rect: CGRect) -> Path
    {
        var path = Path()
        path.move(to: CGPoint(x: rect.width * 0.29, y: rect.height * 0.52))
        path.addLine(to: CGPoint(x: rect.width * 0.44, y: rect.height * 0.67))
        path.addLine(to: CGPoint(x: rect.width * 0.72, y: rect.height * 0.36))
        return path
    }
}

/// Seven days, oldest first. A missed day is an empty ring and nothing more (D12).
private struct WeekMarks: View
{
    let marks: [ForceModel.Mark]

    var body: some View {
        HStack(spacing: 5) {
            ForEach(marks.indices, id: \.self) { index in
                switch marks[index] {
                case .done:
                    Circle().fill(Ash.ink).frame(width: 8, height: 8)
                case .missed:
                    Circle().strokeBorder(Ash.ink3, lineWidth: 1.5).frame(width: 8, height: 8)
                case .off:
                    Color.clear.frame(width: 8, height: 8)
                }
            }
        }
    }
}
