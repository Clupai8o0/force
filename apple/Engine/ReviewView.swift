import ForceEngine
import SwiftUI

struct ReviewView: View
{
    let desk: Desk
    let span: Int
    // The list as it was when this was opened. One that changes meanwhile asks nobody.
    @State private var opened: EngineRecord?

    private var current: EngineRecord? {
        guard case .record(let record) = desk.listed else {
            return nil
        }
        return record
    }

    var body: some View {
        EnginePage {
            Text(span == 7 ? "Last 7 days" : "Last 28 days")
                .font(Face.heading)
                .accessibilityAddTraits(.isHeader)
            if let opened {
                switch desk.review(span, at: opened) {
                case .empty:
                    Text("No days to read yet.")
                        .foregroundStyle(Ash.ink2)
                case .asking:
                    Text("Asking…")
                        .foregroundStyle(Ash.ink2)
                case .words(let answer):
                    EngineAnswer(answer: answer, ask: .review) {
                        self.opened = current
                        desk.again(span)
                    }
                }
            }
        }
        .toolbar(.visible, for: .navigationBar)
        .onAppear {
            opened = current
            desk.open(span)
        }
    }
}
