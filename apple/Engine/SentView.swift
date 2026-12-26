import ForceEngine
import SwiftUI

struct SentView: View
{
    let desk: Desk

    var body: some View {
        EnginePage {
            VStack(alignment: .leading, spacing: 4) {
                Text("What is sent")
                    .font(Face.heading)
                    .accessibilityAddTraits(.isHeader)
                Text("These words, and no others. Looking here sends nothing.")
                    .foregroundStyle(Ash.ink2)
            }
            part("The line", sent(.line))
            part("Last 7 days", sent(.review, span: 7))
            part("Last 28 days", sent(.review, span: 28))
            part("A talk", sent(.talk, message: "(what you write)"))
            part("With every message", Prompt.rules)
        }
        .toolbar(.visible, for: .navigationBar)
    }

    private func sent(_ ask: Ask, span: Int = 7, message: String = "") -> String?
    {
        guard case .record(let record) = desk.listed else {
            return nil
        }
        return Engine.sent(record, ask: ask, span: span, message: message)
    }

    private func part(_ title: String, _ words: String?) -> some View
    {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .accessibilityAddTraits(.isHeader)
            Text(words ?? "Nothing.")
                .font(Face.small)
                .foregroundStyle(Ash.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
    }
}
