import DesignSystem
import SwiftUI

/// AI로 고치기 시트. 모양은 `v2-AIFix` 보드.
struct AIFixSheet: View {
    @Bindable var model: HighlightDetailModel

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbar }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(model.isApplyingAIFix)
    }

    private var title: String {
        if case .suggestion = model.aiFixState { "AI로 고친 결과" } else { "AI로 고치기" }
    }

    @ViewBuilder
    private var content: some View {
        switch model.aiFixState {
        case .idle, .loading:
            ProgressView("고치는 중이에요")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .noChange:
            message("고칠 곳을 찾지 못했어요")
        case .failed(let text):
            message(text)
        case .suggestion(let diff, _):
            List {
                Section("지금") {
                    Text(attributed(diff.old)).sentenceStyle(.sentenceMuted)
                }
                Section {
                    Text(attributed(diff.new)).sentenceStyle(.sentence)
                } header: {
                    HStack {
                        Text("고친 뒤")
                        Spacer()
                        if let chip = model.aiFixChangeText {
                            Text(chip)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tint)
                        }
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: DSSpacing.s1) {
                        if let error = model.aiFixApplyError {
                            Text(error).foregroundStyle(.red)
                        }
                        Text("적용한 뒤에도 직접 다시 고칠 수 있어요. 원문은 따로 보관해요.")
                    }
                }
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if case .suggestion = model.aiFixState {
            ToolbarItem(placement: .cancellationAction) {
                Button("취소") { model.cancelAIFix() }
                    .disabled(model.isApplyingAIFix)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("적용", role: .confirm) { Task { await model.applyAIFix() } }
                    .disabled(model.isApplyingAIFix)
            }
        } else {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { model.cancelAIFix() }
                    .accessibilityLabel("닫기")
            }
        }
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .foregroundStyle(DSColor.inkSecondary)
            .multilineTextAlignment(.center)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// 지운 글자는 취소선, 더한 글자는 강조색.
    private func attributed(_ segments: [TextDiff.Segment]) -> AttributedString {
        var result = AttributedString()
        for segment in segments {
            var part = AttributedString(segment.text)
            switch segment.kind {
            case .same: break
            case .removed:
                part.strikethroughStyle = .single
                part.foregroundColor = .red
            case .added:
                part.foregroundColor = .accentColor
                part.font = .body.bold()
            }
            result += part
        }
        return result
    }
}
