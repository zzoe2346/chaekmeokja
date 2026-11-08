import SwiftUI

struct RootView: View {
    @State private var model = RootModel()

    var body: some View {
        NavigationStack {
            Color.clear
                .navigationTitle(model.title)
        }
    }
}

#Preview {
    RootView()
}
