import SwiftUI

/// The whole list as plain text, so sixteen habits are one paste.
struct EditView: View
{
    let model: ForceModel
    @State private var text = ""
    @FocusState private var focused: Bool
    #if os(iOS)
    @State private var selection: TextSelection?
    /// Whether the cursor has been sent to the end of the list, where a new habit goes.
    @State private var placed = false
    #else
    /// With very large text, the page scrolls instead of squeezing the text box.
    @ScaledMetric(relativeTo: .body) private var leastHeight = 220
    #endif

    private static let example = """
    # Hike the coast track in March
    Vitamins after breakfast
    Gym @ mon-fri 18:00
    > So my back stops hurting
    Floss after brushing @ 21:45
    """

    private static let how = "One habit a line. Add a time or days after @. Under a habit, > and why you do it. # and your goal, if you want one."

    var body: some View {
        scroller
            .onAppear {
                text = model.store?.text ?? ""
                focused = true
            }
    }

    #if os(iOS)
    // One scroller for the whole page, and a text box that grows with the list. A text box that scrolls
    // inside a page that scrolls sends the page to the wrong place once the list is longer than the box.
    private var scroller: some View {
        VStack(spacing: 0) {
            GeometryReader { area in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        heading
                        editor
                            .padding(.vertical, 16)
                    }
                    .frame(maxWidth: 560)
                    .padding(.horizontal, 20)
                    .frame(maxWidth: .infinity, minHeight: area.size.height, alignment: .top)
                }
                // The page opens at the end of the list, where the cursor is, and a new line stays in view.
                .defaultScrollAnchor(.bottom)
                .scrollDismissesKeyboard(.interactively)
            }
            VStack(alignment: .leading, spacing: 0) {
                footer
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
    }
    #else
    private var scroller: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                heading
                editor
                    .padding(.vertical, 16)
                footer
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .containerRelativeFrame(.vertical) { height, _ in max(height, leastHeight) }
        }
        .scrollBounceBehavior(.basedOnSize)
    }
    #endif

    @ViewBuilder private var heading: some View {
        Text("Your list")
            .font(Face.title)
            .foregroundStyle(Ash.ink)
            .accessibilityAddTraits(.isHeader)
        Text(model.hasHabits ? Self.how : "\(Self.how) Start with a few, each tied to something you already do.")
            .font(Face.body)
            .foregroundStyle(Ash.ink2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 4)
    }

    /// The message, when there is one, and the buttons.
    @ViewBuilder private var footer: some View {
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

    private var editor: some View {
        box
            .font(Face.body)
            .lineSpacing(6)
            .foregroundStyle(Ash.ink)
            .autocorrectionDisabled()
            .focused($focused)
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

    #if os(iOS)
    private var box: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                // Keeps the box as tall as the example, at any text size.
                Text(Self.example)
                    .hidden()
                TextField("", text: $text, selection: $selection, axis: .vertical)
                    .lineLimit(3...)
                    .onChange(of: selection) {
                        // The system opens the box with the cursor near the start. Once, send it to the end.
                        if !placed, selection != nil {
                            placed = true
                            selection = TextSelection(insertionPoint: text.endIndex)
                        }
                    }
            }
            // The rest of the box. A tap there goes to the end of the list.
            Color.clear
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture {
                    selection = TextSelection(insertionPoint: text.endIndex)
                    focused = true
                }
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, Self.exampleTop)
    }
    #else
    private var box: some View {
        TextEditor(text: $text)
            .scrollContentBackground(.hidden)
            .padding(10)
    }
    #endif

    // The text box insets its first line by a different amount on each system.
    #if os(macOS)
    private static let exampleTop: CGFloat = 10
    #else
    private static let exampleTop: CGFloat = 18
    #endif
}
