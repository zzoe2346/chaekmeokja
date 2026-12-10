import DesignSystem
import SwiftUI

/// 스캔 전체 화면. 카메라 → "완료" 뒤 책 고르기 시트 → (책을 고르면) 사진을 넣고 되짚어 보기로.
struct ScanView: View {
    @State var model: ScanModel

    var body: some View {
        ZStack {
            DSColor.camera.ignoresSafeArea()
            if let capture = model.capture {
                CaptureView(model: capture)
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
        // 카메라 → 저장 중 → 실패 안내가 같은 화면 안 단계라 흐려지며 바꾼다.
        .dsPhaseTransition(model.capture == nil, model.isSaving)
        .dsAnimation(value: model.message)
        .sheet(
            isPresented: $model.isBookPickerPresented,
            onDismiss: { Task { await model.bookPickerDidDismiss() } }
        ) {
            if let bookPicker = model.bookPicker {
                BookPickerSheet(model: bookPicker)
            }
        }
        .confirmationDialog(
            String(localized: .scanDiscardTitle), isPresented: $model.showsDiscardConfirm, titleVisibility: .visible
        ) {
            Button(String(localized: .scanDiscardKeep), role: .cancel) { model.keepPhotos() }
            Button(String(localized: .scanDiscardConfirm), role: .destructive) { model.discard() }
        } message: {
            Text(model.discardMessage)
        }
    }
}
