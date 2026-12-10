import DesignSystem
import SwiftUI

/// 스캔 전체 화면. 카메라(셔터 위 넣을 곳 띠) → "완료" 뒤 사진을 넣고 문장 고르기로.
struct ScanView: View {
    @State var model: ScanModel

    var body: some View {
        ZStack {
            DSColor.camera.ignoresSafeArea()
            if let capture = model.capture {
                CaptureView(model: capture, scan: model)
                    .id(ObjectIdentifier(capture))
                    .sheet(
                        isPresented: $model.isOtherBookPresented,
                        onDismiss: { Task { await model.otherBookDidDismiss() } }
                    ) {
                        if let picker = model.otherBookPicker {
                            BookPickerSheet(model: picker)
                        }
                    }
            } else if let message = model.message {
                VStack(spacing: DSSpacing.s4) {
                    Text(message)
                        .dsTextStyle(.body)
                        .foregroundStyle(DSColor.onCamera)
                        .multilineTextAlignment(.center)
                    Button(ErrorText.retry, systemImage: "arrow.clockwise") { Task { await model.finish() } }
                        .dsCapsule()
                }
                .padding(DSSpacing.s5)
            } else if model.isSaving {
                DSLoadingState()
                    .tint(DSColor.onCamera)
            }
        }
        // 카메라 → 저장 중 → 실패 안내가 같은 화면 안 단계라 흐려지며 바꾼다.
        .dsPhaseTransition(model.capture == nil, model.isSaving)
        .dsAnimation(value: model.message)
        .task { await model.loadStrip() }
    }
}
