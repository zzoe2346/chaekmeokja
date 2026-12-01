import DesignSystem
import SwiftUI

/// 문장 상세의 "내 감상" 칸. 울림 슬라이더, 감정 칩, 한 줄 감상. 고르면 바로 저장하고, 한 줄 감상은 입력을 마치면 저장한다.
/// 소제목 옆에 도움말을 두지 않는다(SEO-207).
struct FeelingSection: View {
    @Bindable var editor: FeelingEditor
    @FocusState private var isMemoFocused: Bool
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: DSSpacing.s3) {
                subtitle(.feelingRatingTitle)
                DSLevelSlider(
                    levels: FeelingCopy.levels, selection: editor.value.rating, copy: FeelingCopy.sliderCopy
                ) { rating in
                    Task { await editor.selectRating(rating) }
                }
            }
            .padding(.vertical, DSSpacing.s1)

            VStack(alignment: .leading, spacing: DSSpacing.s3) {
                subtitle(.feelingEmotionsTitle)
                DSFlowLayout(spacing: DSSpacing.s2) {
                    ForEach(editor.emotionChoices, id: \.self) { emotion in
                        DSChip(
                            FeelingCopy.emotionTitle(emotion),
                            kind: .choice(isOn: editor.value.emotions.contains(emotion))
                        ) {
                            Task { await editor.toggleEmotion(emotion) }
                        }
                    }
                }
                .dsAnimation(DSMotion.press, value: editor.value.emotions)
            }
            .padding(.vertical, DSSpacing.s1)

            VStack(alignment: .leading, spacing: DSSpacing.s2) {
                subtitle(.feelingMemoTitle)
                TextField(
                    String(localized: .feelingMemoPlaceholder),
                    text: Binding(get: { editor.value.memo }, set: { editor.setMemo($0) }),
                    axis: .vertical
                )
                .lineLimit(2...5)
                .dsTextStyle(.body)
                .focused($isMemoFocused)
                .onChange(of: isMemoFocused) { _, isFocused in
                    if !isFocused { Task { await editor.saveMemo() } }
                }
                if isMemoFocused, let counter = editor.memoCounterText {
                    EditFieldFooter(error: nil, counter: counter, isOverLimit: false)
                }
            }
            .padding(.vertical, DSSpacing.s1)
        } header: {
            DSSectionHeader(String(localized: .feelingSectionTitle))
        }
        // 쓰는 중에 앱을 내리면 그때까지 쓴 것을 저장한다. 화면을 떠날 때는 문장 상세가 저장한다.
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { Task { await editor.saveMemo() } }
        }
    }

    private func subtitle(_ key: LocalizedStringResource) -> some View {
        Text(key)
            .dsTextStyle(.sectionTitle)
            .foregroundStyle(DSColor.inkSecondary)
    }
}

/// 감상 저장 실패 띠(SEO-230). 알림창 대신 화면 아래에 뜬다. `FeelingSection`을 담은 목록에 붙인다.
private struct FeelingErrorToast: ViewModifier {
    @Bindable var editor: FeelingEditor

    func body(content: Content) -> some View {
        content
            .dsToast(editor.isErrorPresented ? editor.error : nil) { editor.isErrorPresented = false }
    }
}

extension View {
    /// 감상 저장 실패를 화면 아래 띠로 보인다.
    func feelingErrorToast(_ editor: FeelingEditor) -> some View {
        modifier(FeelingErrorToast(editor: editor))
    }
}
