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
                DSLoadingState()
            }
        }
        // 모델을 만들기 전 빈 자리에서 내용으로 흐려지며 바꾼다. 같은 화면 안 단계다.
        .dsPhaseTransition(model == nil)
        .navigationTitle(AccountDeleteModel.title(isGuest: appModel.isGuest))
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

    private var otherText: Binding<String> {
        Binding(get: { model.otherText }, set: { model.setOtherText($0) })
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: DSSpacing.s2) {
                    Text(model.warningBody)
                    Text(model.afterDeleteBody)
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
                    // 기본 목록 버튼은 글자를 강조색으로 칠해 링크처럼 보인다.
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
                            Text(counter).dsTextStyle(.note).foregroundStyle(DSColor.inkSecondary)
                        }
                    }
                }
            } header: {
                Text(.accountDeleteReasonHeader)
            } footer: {
                Text(model.reasonFooter)
            }
        }
        .dsListBackground()
        .listStyle(.insetGrouped)
        // 다른 시트·푸시 화면처럼 "취소"는 위 왼쪽, 주 버튼은 아래에 고정.
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: .accountDeleteCancel)) { dismiss() }
                    .disabled(model.isDeleting)
            }
        }
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: DSSpacing.s2) {
                // 지우기 실패는 띠가 아니라 버튼 바로 위 한 줄. 버튼 동작 실패라서.
                if let banner = model.banner {
                    DSInlineError(banner, alignment: .center)
                }
                // 지우는 동안 버튼 글자 옆에 작은 돌림표. 화면 전체는 아래 `.disabled`가 끈다.
                Button {
                    Task { await model.requestDelete() }
                } label: {
                    DSBusyLabel(String(localized: .accountDeleteContinue), isBusy: model.isDeleting)
                }
                .dsPrimary(fullWidth: true)
            }
            .padding(.horizontal, DSSpacing.s4)
            .padding(.bottom, DSSpacing.s2)
        }
        .disabled(model.isDeleting)
        // 나가는 길은 위 "취소" 하나다. 뒤로 가기 단추를 숨기면 가장자리 밀기도 꺼져
        // 지우는 중에 화면을 떠나지 못한다.
        .navigationBarBackButtonHidden(true)
        #if DEBUG
            .screenFailingAction(when: true) {
                model.select(.notUsing)
                await model.requestDelete()
                await model.confirmDelete()
            }
        #endif
        // 버튼 위 실패 한 줄은 VoiceOver가 바로 읽게 알린다(띠였을 때와 같음, H-16).
        .onChange(of: model.banner) { _, banner in
            if let banner { AccessibilityNotification.Announcement(banner).post() }
        }
        .alert(
            model.isGuest
                ? String(localized: .accountDeleteGuestConfirmTitle) : String(localized: .accountDeleteConfirmTitle),
            isPresented: Binding(
                get: { model.isConfirmPresented && !model.isDeleting },
                set: { if !$0 && !model.isDeleting { model.cancelDelete() } }
            )
        ) {
            Button(String(localized: .accountDeleteCancel), role: .cancel) { model.cancelDelete() }
            Button(String(localized: .accountDeleteConfirmDelete), role: .destructive) {
                Task { await model.confirmDelete() }
            }
        } message: {
            Text(model.confirmMessage)
        }
    }
}
