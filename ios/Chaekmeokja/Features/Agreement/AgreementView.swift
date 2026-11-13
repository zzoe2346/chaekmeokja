import DesignSystem
import SwiftUI

/// 시작하기 전에(`v2-Agreement`). 나이 확인과 약관 고지.
struct AgreementView: View {
    @State private var model: AgreementModel

    init(appModel: AppModel, urlOpener: any URLOpening) {
        _model = State(initialValue: AgreementModel(appModel: appModel, urlOpener: urlOpener))
    }

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            Text("시작하기 전에")
                .font(.title.bold())
                .padding(.top, 96)
            Text("책먹자를 쓰려면 아래 내용을 확인해 주세요")
                .foregroundStyle(DSColor.inkSecondary)
            VStack(spacing: 0) {
                Toggle(isOn: $model.ageConfirmed) {
                    Text("만 14세 이상이에요").font(.body.weight(.semibold))
                }
                .toggleStyle(.switch)
                .tint(DSColor.brand)  // QA10-08
                .frame(minHeight: 56)
                Divider()
                linkRow("이용약관", detail: nil, action: model.openTerms)
                Divider()
                linkRow("개인정보 처리방침", detail: "사진과 문장의 국외 이전 포함", action: model.openPrivacy)
            }
            .padding(.horizontal, DSSpacing.s4)
            .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
            .padding(.top, DSSpacing.s6)
            Text("시작하기를 누르면 위 약관과 처리방침을 확인한 것으로 봐요")
                .font(.footnote)
                .foregroundStyle(DSColor.inkSecondary)
                .padding(.horizontal, DSSpacing.s4)
            Spacer()
            if let message = model.errorMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(DSColor.warning)
                    .frame(maxWidth: .infinity)
            }
            Button("시작하기") {
                Task { await model.start() }
            }
            .dsPrimary(fullWidth: true)
            .disabled(!model.canStart)
        }
        .padding(.horizontal, DSSpacing.s4)
        .padding(.bottom, DSSpacing.s6)
        .background(DSColor.bg)
    }

    private func linkRow(_ title: String, detail: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                    Text(title).foregroundStyle(DSColor.ink)
                    if let detail {
                        Text(detail).font(.subheadline).foregroundStyle(DSColor.inkSecondary)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(DSColor.inkTertiary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
