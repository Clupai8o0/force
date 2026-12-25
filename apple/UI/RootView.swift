import SwiftUI

/// The app: the list, the edit box and the settings, one at a time.
struct RootView<Permission: View>: View
{
    let model: ForceModel
    @ViewBuilder let permission: Permission

    var body: some View {
        Group {
            switch model.screen {
            case .list:
                ListView(model: model)
            case .edit:
                EditView(model: model)
            case .settings:
                SettingsView(model: model) { permission }
            }
        }
        .padding(.top, 20)
        .background(Ash.bg)
        .preferredColorScheme(.dark)
    }
}
