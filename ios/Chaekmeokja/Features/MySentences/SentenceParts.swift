import DesignSystem
import SwiftUI

/// 문장 탭의 문장 하나를 이루는 부품. 목록 줄과 한 장씩 보기의 장이 같은 부품을 같은 차례로 쓴다:
/// 문장 → 울림 → 한 줄 감상 → 출처 줄(표지, 책과 쪽, 남긴 날). 크기와 바탕 색만 다르다.
struct SentenceFeelingParts: View {
    let row: MySentencesModel.Row
    let noteColor: Color
    let noteLineLimit: Int

    var body: some View {
        if let feeling = row.feeling {
            FeelingLine(feeling)
        }
        if let note = row.feelingNote {
            // 내 한 줄 감상. 흐린 본명조, 움직임 없이 보인다. 고치기는 상세에서.
            Text(note)
                .sentenceStyle(.sentenceMuted)
                .foregroundStyle(noteColor)
                .lineLimit(noteLineLimit)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// 출처 줄: 작은 표지, 그 옆에 출처(책, 쪽)와 아래 남긴 날.
struct SentenceSourceLine: View {
    let row: MySentencesModel.Row
    let ink: Color
    let inkSecondary: Color

    var body: some View {
        HStack(alignment: .center, spacing: DSSpacing.s3) {
            if let title = row.bookTitle {
                BookCover(.s, title: title, paletteIndex: row.paletteIndex, imageURL: row.coverURL)
            }
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                if let source = row.sourceText {
                    Text(source)
                        .dsTextStyle(.body)
                        .foregroundStyle(ink)
                        .lineLimit(1)
                }
                Text(row.dateText)
                    .dsTextStyle(.meta)
                    .foregroundStyle(inkSecondary)
            }
            Spacer(minLength: 0)
        }
    }
}
