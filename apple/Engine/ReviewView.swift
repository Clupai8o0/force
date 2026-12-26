import ForceEngine
import SwiftUI

struct ReviewView: View
{
    let desk: Desk
    let span: Int
    @Environment(\.dismiss) private var dismiss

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
            case nil:
                EmptyView()
            }
        }
        .toolbar(.visible, for: .navigationBar)
        // This screen is there only while it has a review to show. Today says why there is none.
        .onChange(of: desk.review(span) == nil, initial: true) { _, gone in
            if gone {
                dismiss()
            }
        }
    }
}
