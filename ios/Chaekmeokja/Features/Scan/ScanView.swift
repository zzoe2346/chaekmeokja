import DesignSystem
import SwiftUI

/// 스캔 전체 화면. 카메라(셔터 위 넣을 곳 띠) → "완료" 뒤 고른 곳에 사진을 넣고, 책이면 되짚어 보기로.
struct ScanView: View {
    @State var model: ScanModel

    var body: some View {
        ZStack {
            DSColor.camera.ignoresSafeArea()
            if let capture = model.capture {
                CaptureView(model: capture, scan: model)
                    .id(ObjectIdentifier(capture))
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
        .sheet(
            isPresented: $model.isBookPickerPresented,
            onDismiss: { Task { await model.bookPickerDidDismiss() } }
        ) {
            if let bookPicker = model.bookPicker {
                BookPickerSheet(model: bookPicker)
            }
        }
        .task { await model.loadStrip() }
    }
}
