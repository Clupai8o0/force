import SwiftUI

/// The whole list as plain text, so sixteen habits are one paste.
struct EditView: View
{
    let model: ForceModel
    @State private var text = ""
    @FocusState private var focused: Bool

    private static let example = """
    Weigh-in @ 7:00
    Gym @ mon-fri
    Brush and floss @ 21:45
    Water
    """

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Your list")
                .font(Face.title)
                .foregroundStyle(Ash.ink)
                .accessibilityAddTraits(.isHeader)
            Text("One habit a line. Add a time or days after @.")
                .font(Face.body)
                .foregroundStyle(Ash.ink2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
            editor
                .padding(.vertical, 16)
            if let message = model.message {
                Text(message)
                    .font(Face.body)
                    .foregroundStyle(Ash.ink)
                    .padding(.bottom, 12)
            }
            HStack(spacing: 12) {
                if model.hasHabits {
                    Button("Cancel") {
                        model.message = nil
                        model.screen = .list
                    }
                    .buttonStyle(WideButton())
                    .keyboardShortcut(.cancelAction)
                }
                Button("Save") { _ = model.save(text: text) }
                    .buttonStyle(WideButton(filled: true))
                    .keyboardShortcut("s")
                    .disabled(model.store == nil)
            }
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            text = model.store?.text ?? ""
            focused = true
        }
    }

    private var editor: some View {
        TextEditor(text: $text)
            .font(Face.body)
            .lineSpacing(6)
            .foregroundStyle(Ash.ink)
            .scrollContentBackground(.hidden)
            .autocorrectionDisabled()
            .focused($focused)
            .padding(10)
            .background(alignment: .topLeading) {
                if text.isEmpty {
                    Text(Self.example)
                        .font(Face.body)
                        .lineSpacing(6)
                        .foregroundStyle(Ash.ink3)
                        .padding(.leading, 15)
                        .padding(.top, Self.exampleTop)
                        .accessibilityHidden(true)
                }
            }
            .background(Ash.bg2, in: RoundedRectangle(cornerRadius: 12))
            .accessibilityLabel("Your list")
    }

    // The text box insets its first line by a different amount on each system.
    #if os(macOS)
    private static let exampleTop: CGFloat = 10
    #else
    private static let exampleTop: CGFloat = 18
    #endif
}
