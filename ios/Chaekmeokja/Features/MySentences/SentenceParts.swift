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

/// 출처 줄: 아주 작은 표지 옆에 출처(책, 쪽)와 남긴 날을 한 줄로. 책 제목이 길면 출처가 먼저 줄고 날짜는 접히지 않는다.
struct SentenceSourceLine: View {
    let row: MySentencesModel.Row
    let ink: Color

    var body: some View {
        HStack(alignment: .center, spacing: DSSpacing.s2) {
            if let title = row.bookTitle {
                BookCover(.xs, title: title, paletteIndex: row.paletteIndex, imageURL: row.coverURL)
            }
            if let source = row.sourceText {
                Text(source)
                    .lineLimit(1)
            }
            Text(row.dateText)
                .layoutPriority(1)
            Spacer(minLength: 0)
        }
        .dsTextStyle(.meta)
        .foregroundStyle(ink)
    }
}
