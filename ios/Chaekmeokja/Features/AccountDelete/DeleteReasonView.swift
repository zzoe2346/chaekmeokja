import DesignSystem
import SwiftUI

/// 계정 삭제 사유(`v2-DeleteReason`)와 확인(`v2-DeleteConfirm`). 설정(S17) 위에 쌓인다.
struct DeleteReasonView: View {
    @Environment(AppModel.self) private var appModel
    @State private var model: AccountDeleteModel?

    var body: some View {
        Group {
            if let model {
                DeleteReasonContent(model: model)
            } else {
                ProgressView()
            }
        }
        .navigationTitle("계정 지우기")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if model == nil {
                model = appModel.makeAccountDeleteModel()
            }
        }
    }
}

private struct DeleteReasonContent: View {
    let model: AccountDeleteModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    private var otherText: Binding<String> {
        Binding(get: { model.otherText }, set: { model.setOtherText($0) })
    }

    var body: some View {
        List {
            Section {
                Text("계정을 지우면 남긴 문장, 찍은 사진, 해보기가 모두 지워지고 되돌릴 수 없어요")
            }
            Section {
                ForEach(AccountDeleteModel.Reason.allCases) { reason in
                    Button {
                        model.select(reason)
                    } label: {
                        HStack {
                            Text(reason.title).foregroundStyle(DSColor.ink)
                            Spacer()
                            if model.reason == reason {
                                Image(systemName: "checkmark").foregroundStyle(DSColor.brand)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    // 기본 목록 버튼은 글자를 강조색으로 칠해 링크처럼 보인다(QA6-08).
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(model.reason == reason ? .isSelected : [])
                }
                if model.reason == .other {
                    VStack(alignment: .trailing, spacing: 4) {
                        TextField("기타 사유", text: otherText, axis: .vertical)
                            .lineLimit(3...6)
                        if let counter = model.otherTextCounter {
                            Text(counter).font(.footnote).foregroundStyle(DSColor.inkSecondary)
                        }
                    }
                }
            } header: {
                Text("떠나는 이유를 알려 주시겠어요? (선택)")
            } footer: {
                Text("사유는 계정과 연결하지 않고 남겨요")
            }
            Section {
                // 바탕 없는 버튼 줄이라 구분선도 숨긴다. 남기면 가운데 "취소" 글자에 맞춰 반만 그어진다.
                Button("계속") { Task { await model.requestDelete() } }
                    .dsPrimary(fullWidth: true)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                Button("취소") { dismiss() }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
        }
        .listStyle(.insetGrouped)
        .disabled(model.isDeleting)
        // 뒤로 가기 단추를 숨기면 스택의 가장자리 밀기도 꺼진다.
        .navigationBarBackButtonHidden(model.isDeleting)
        .overlay {
            if model.isDeleting {
                ProgressView()
            }
        }
        .alert(
            "계정을 지울까요?",
            isPresented: Binding(
                get: { model.isConfirmPresented && !model.isDeleting },
                set: { if !$0 && !model.isDeleting { model.cancelDelete() } }
            )
        ) {
            Button("취소", role: .cancel) { model.cancelDelete() }
            Button("지우기", role: .destructive) { Task { await model.confirmDelete() } }
        } message: {
            Text(model.confirmMessage)
        }
        .safeAreaInset(edge: .bottom) {
            if let banner = model.banner {
                Text(banner)
                    .font(.subheadline)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(.regularMaterial, in: .rect(cornerRadius: DSRadius.lg))
                    .padding()
                    .onTapGesture { model.dismissBanner() }
                    .task(id: banner) {
                        // VoiceOver로 읽어 주고, VoiceOver가 켜져 있으면 저절로 닫지 않는다(H-16).
                        AccessibilityNotification.Announcement(banner).post()
                        guard !voiceOverEnabled else { return }
                        try? await Task.sleep(for: .seconds(4))
                        model.dismissBanner()
                    }
            }
        }
    }
}
