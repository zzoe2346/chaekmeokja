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
                VStack(alignment: .leading, spacing: DSSpacing.s2) {
                    Text("계정을 지우면 남긴 문장, 찍은 사진, 해보기가 모두 지워지고 되돌릴 수 없어요")
                    Text("바로 로그인이 끊기고, 7일 안에 모든 기록이 지워져요")
                        .foregroundStyle(DSColor.inkSecondary)
                }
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
                    VStack(alignment: .trailing, spacing: DSSpacing.s1) {
                        TextField(
                            String(localized: .accountDeleteOtherReasonPlaceholder), text: otherText, axis: .vertical
                        )
                        .lineLimit(3...6)
                        if let counter = model.otherTextCounter {
                            Text(counter).font(.footnote).foregroundStyle(DSColor.inkSecondary)
                        }
                    }
                }
            } header: {
                Text(.accountDeleteReasonHeader)
            } footer: {
                Text(.accountDeleteReasonFooter)
            }
        }
        .listStyle(.insetGrouped)
        // 다른 시트·푸시 화면처럼 "취소"는 위 왼쪽, 주 버튼은 아래에 고정(QA13-19).
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("취소") { dismiss() }
                    .disabled(model.isDeleting)
            }
        }
        .safeAreaBar(edge: .bottom) {
            Button("계속") { Task { await model.requestDelete() } }
                .dsPrimary(fullWidth: true)
                .padding(.horizontal, DSSpacing.s4)
                .padding(.bottom, DSSpacing.s2)
        }
        .disabled(model.isDeleting)
        // 나가는 길은 위 "취소" 하나다. 뒤로 가기 단추를 숨기면 가장자리 밀기도 꺼져
        // 지우는 중에 화면을 떠나지 못한다.
        .navigationBarBackButtonHidden(true)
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
                DSToast(banner)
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
