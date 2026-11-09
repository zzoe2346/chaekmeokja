import DesignSystem
import SwiftUI

/// 독서 중(S05, `v2-Reading`). 시안의 닫기 버튼은 두지 않는다(spec Decisions, SES-03).
struct ReadingView: View {
    @State private var model: ReadingModel
    @Environment(\.scenePhase) private var scenePhase

    init(model: ReadingModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        VStack(spacing: DSSpacing.s4) {
            HStack {
                Spacer()
                if let photos = model.photoCountText {
                    Text(photos)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.inkSecondary)
                }
            }
            .overlay {
                Text(model.bookTitle ?? "")
                    .font(.headline)
                    .lineLimit(1)
            }
            Spacer()
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                Text(model.elapsedText ?? "")
                    .font(.system(size: 64, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
            Text("책에 집중하세요")
                .font(.subheadline)
                .foregroundStyle(DSColor.inkSecondary)
            Spacer()
            if let message = model.message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(DSColor.inkSecondary)
            }
            // 촬영 버튼(S06)은 단위 8이 붙인다.
            Button(model.message == nil ? "독서 끝" : "다시 해 보기") {
                Task {
                    // 들어올 때 불러오지 못했으면 다시 불러온다.
                    if model.session == nil { await model.onAppear() } else { await model.endReading() }
                }
            }
            .dsPrimary()
            .disabled(model.isEnding || (model.session == nil && model.message == nil))
        }
        .padding(DSSpacing.s4)
        .interactiveDismissDisabled()
        .task { await model.onAppear() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.sceneBecameActive() } }
        }
    }
}
