import SwiftUI

#if DEBUG
    import DesignSystem
#endif

struct RootView: View {
    @State private var model = RootModel()

    var body: some View {
        NavigationStack {
            Color.clear
                .navigationTitle(model.title)
                #if DEBUG
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            NavigationLink("컴포넌트 보기") {
                                ComponentGallery()
                            }
                        }
                    }
                #endif
        }
    }
}

#Preview {
    RootView()
}
