import DesignSystem
import SwiftUI

/// 독서를 마친 뒤 끝 시트의 감상 한 장(SEO-208). 방금 확정한 문장 하나와 울림 슬라이더, 감정 칩, 한 줄 감상.
/// 부품과 편집 상태는 문장 상세의 "내 감상" 칸(`FeelingSection`)과 같다. 울림과 감정은 고르면 바로 저장하고,
/// 한 줄 감상은 끝 시트가 다음 문장으로 넘기거나 닫을 때 저장한다. 건너뛰면 쓰던 글은 보내지 않는다.
struct FeelingStepView: View {
    let text: String
    @Bindable var editor: FeelingEditor
    @FocusState private var isMemoFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s6) {
            Text(text)
                .sentenceStyle(SentenceLength.tier(text).style)
                .lineLimit(6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(DSSpacing.s4)
                .background(DSColor.surfaceSunken, in: .rect(cornerRadius: DSRadius.lg))

            VStack(alignment: .leading, spacing: DSSpacing.s3) {
                subtitle(.feelingRatingTitle)
                DSLevelSlider(
                    levels: FeelingCopy.levels, selection: editor.value.rating, copy: FeelingCopy.sliderCopy
                ) { rating in
                    Task { await editor.selectRating(rating) }
                }
            }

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
                .padding(DSSpacing.s3)
                .background(DSColor.surfaceSunken, in: .rect(cornerRadius: DSRadius.md))
                if isMemoFocused, let counter = editor.memoCounterText {
                    EditFieldFooter(error: nil, counter: counter, isOverLimit: false)
                }
            }
        }
        .alert(editor.error ?? "", isPresented: $editor.isErrorPresented) {
            Button(String(localized: .highlightDismiss), role: .cancel) {}
        }
    }

    private func subtitle(_ key: LocalizedStringResource) -> some View {
        Text(key)
            .dsTextStyle(.sectionTitle)
            .foregroundStyle(DSColor.inkSecondary)
    }
}
