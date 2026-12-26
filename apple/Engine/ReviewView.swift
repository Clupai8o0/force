import ForceEngine
import SwiftUI

struct ReviewView: View
{
    let desk: Desk
    let span: Int

    var body: some View {
        EnginePage {
            Text(span == 7 ? "Last 7 days" : "Last 28 days")
                .font(Face.heading)
                .accessibilityAddTraits(.isHeader)
            switch desk.review(span) {
            case .empty:
                Text("No days to read yet.")
                    .foregroundStyle(Ash.ink2)
            case .asking:
                Text("Asking…")
                    .foregroundStyle(Ash.ink2)
            case .words(let answer):
                EngineAnswer(answer: answer, ask: .review) { desk.again(span) }
            }
        }
        .toolbar(.visible, for: .navigationBar)
        .onAppear { desk.open(span) }
    }
}
