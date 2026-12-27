import ForceCore
import ForceEngine
import SwiftUI

struct TodayView: View
{
    let desk: Desk
    let show: (EngineScreen) -> Void
    @State private var words = ""
    @FocusState private var writing: Bool

    private var date: Date {
        let day = if case .record(let record) = desk.listed {
            record.today
        } else {
            Moment(Date(), timeZone: .current, dayStart: Settings().dayStart).day
        }
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else {
            return Date()
        }
        return Calendar(identifier: .gregorian).date(from:
            DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) ?? Date()
    }

    var body: some View {
        EnginePage {
            VStack(alignment: .leading, spacing: 2) {
                Text(date.formatted(.dateTime.weekday(.wide)))
                    .font(Face.heading)
                    .accessibilityAddTraits(.isHeader)
                Text(date.formatted(.dateTime.day().month(.wide)))
                    .foregroundStyle(Ash.ink2)
            }
            switch desk.listed {
            case .record:
                line
                HStack(spacing: 12) {
                    Button("Last 7 days") { show(.review(7)) }
                        .buttonStyle(WideButton())
                    Button("Last 28 days") { show(.review(28)) }
                        .buttonStyle(WideButton())
                }
                talk
            case .noList:
                Text("Force has no list on this phone yet.")
                    .font(.title3)
            case .unreadable:
                Text("Couldn't read your list.")
                    .font(.title3)
            case nil:
                EmptyView()
            }
            HStack {
                Button("What is sent") { show(.sent) }
                    .buttonStyle(QuietButton())
                Spacer(minLength: 12)
                Button("Settings") { show(.settings) }
                    .buttonStyle(QuietButton())
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    @ViewBuilder private var line: some View {
        switch desk.line {
        case .empty:
            Text("Nothing to say today.")
                .font(.title3)
                .foregroundStyle(Ash.ink2)
        case .asking:
            Text("Asking…")
                .font(.title3)
                .foregroundStyle(Ash.ink2)
        case .words(let answer):
            EngineAnswer(answer: answer, ask: .line) { desk.again(nil) }
        }
    }

    private var talk: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(Array(desk.talk.enumerated()), id: \.offset) { _, entry in
                switch entry {
                case .yours(let text):
                    Text(text)
                        .foregroundStyle(Ash.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                case .back(let answer):
                    EngineAnswer(answer: answer, ask: .talk)
                }
            }
            if desk.talking {
                Text("Asking…")
                    .foregroundStyle(Ash.ink2)
            }
            TextField("Ask about your days", text: $words,
                prompt: Text("Ask about your days").foregroundStyle(Ash.ink3), axis: .vertical)
                .font(Face.body)
                .textFieldStyle(.plain)
                .lineLimit(1...5)
                .focused($writing)
                .padding(12)
                .frame(minHeight: Face.target)
                .background(Ash.bg2, in: RoundedRectangle(cornerRadius: 12))
            Button("Ask") {
                if desk.ask(words) != nil {
                    words = ""
                    // The answer lands where the keyboard is.
                    writing = false
                }
            }
            .buttonStyle(WideButton())
        }
    }
}
