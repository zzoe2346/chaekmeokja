import SwiftUI

/// 읽기 전용 감상 칸(SEO-233). 오늘의 문장에서 그때 남긴 울림, 감정, 한 줄 감상을 보이고, 고치기는 문장 상세로 보낸다.
/// 머리는 카드 밖 소제목(`DSSectionHeader`, SEO-252)으로 늘 그린다. 감상이 있으면 소제목 옆에 "고치기" 캡슐,
/// 없으면 카드 안에 연필·글자·꺾쇠 줄 하나("이 문장에 감상 남기기")를 둔다. 줄 전체가 버튼이다.
/// 문구는 화면이 넘긴다.
public struct FeelingSummary: View {
    /// 보일 감상. 울림 이름과 뜻, 감정 이름, 한 줄 감상.
    public struct Content: Equatable, Sendable {
        public let levelName: String?
        public let levelMeaning: String?
        public let emotions: [String]
        public let memo: String?

        public init(levelName: String?, levelMeaning: String?, emotions: [String], memo: String?) {
            self.levelName = levelName
            self.levelMeaning = levelMeaning
            self.emotions = emotions
            self.memo = memo
        }
    }

    /// 뷰가 그리는 값.
    public struct Parts: Equatable {
        /// "고치기" 캡슐이 붙는 칸 머리. 감상이 없으면 nil(소제목만 그린다).
        public let header: String?
        /// 버튼 글자. 감상이 있으면 고치기, 없으면 남기기.
        public let buttonTitle: String
        public let content: Content?
        /// 감상이 없을 때 카드 안 남기기 줄 글자. 감상이 있으면 nil.
        public let leaveRowTitle: String?
    }

    let title: String
    let editTitle: String
    let emptyTitle: String
    let content: Content?
    let onEdit: @MainActor () -> Void

    public init(
        title: String,
        editTitle: String,
        emptyTitle: String,
        content: Content?,
        onEdit: @escaping @MainActor () -> Void
    ) {
        self.title = title
        self.editTitle = editTitle
        self.emptyTitle = emptyTitle
        self.content = content
        self.onEdit = onEdit
    }

    public var parts: Parts {
        Parts(
            header: content == nil ? nil : title,
            buttonTitle: content == nil ? emptyTitle : editTitle,
            content: content,
            leaveRowTitle: content == nil ? emptyTitle : nil
        )
    }

    public var body: some View {
        let parts = parts
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            if parts.header != nil {
                // 머리는 카드 밖 소제목, 옆에 캡슐(SEO-252). 큰 글자에서 한 줄에 안 들어가면 캡슐이 머리 아래로 내려간다.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: DSSpacing.s2) {
                        DSSectionHeader(title)
                        editButton(parts.buttonTitle)
                    }
                    VStack(alignment: .leading, spacing: DSSpacing.s2) {
                        DSSectionHeader(title)
                        editButton(parts.buttonTitle)
                    }
                }
                // 소제목은 카드 안 글자 선(`s4`)에 맞춘다(SEO-252).
                .padding(.horizontal, DSSpacing.s4)
            } else {
                DSSectionHeader(title)
                    .padding(.horizontal, DSSpacing.s4)
            }
            card(parts)
        }
    }

    /// 감상 카드. 감상이 있으면 내용, 없으면 남기기 줄 하나. 카드 안에는 머리 글자가 없다.
    private func card(_ parts: Parts) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            if let content = parts.content {
                contentView(content)
            } else if let leaveRowTitle = parts.leaveRowTitle {
                leaveRow(leaveRowTitle)
            }
        }
        .padding(DSSpacing.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
        .dsCardShadow()
    }

    @ViewBuilder
    private func contentView(_ content: Content) -> some View {
        if let levelName = content.levelName {
            // 울림 이름 옆에 뜻. 큰 글자에서 한 줄에 안 들어가면 뜻이 아래로 내려간다.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: DSSpacing.s2) {
                    levelNameText(levelName)
                    levelMeaningText(content.levelMeaning)
                }
                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                    levelNameText(levelName)
                    levelMeaningText(content.levelMeaning)
                }
            }
        }
        if !content.emotions.isEmpty {
            DSFlowLayout(spacing: DSSpacing.s2) {
                ForEach(content.emotions, id: \.self) { emotion in
                    StatusChip(emotion, tone: .muted)
                }
            }
        }
        if let memo = content.memo {
            Text(memo)
                .dsTextStyle(.body)
                .foregroundStyle(DSColor.inkSecondary)
        }
    }

    /// 감상이 없을 때 카드 안 줄. "N권 보기" 줄처럼 줄 전체가 버튼이다.
    private func leaveRow(_ title: String) -> some View {
        Button(action: onEdit) {
            HStack(spacing: DSSpacing.s3) {
                Image(systemName: "pencil")
                    .foregroundStyle(DSColor.brand)
                    .accessibilityHidden(true)
                Text(title)
                    .dsTextStyle(.body)
                    .foregroundStyle(DSColor.ink)
                Spacer(minLength: DSSpacing.s2)
                DSChevron()
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func editButton(_ title: String) -> some View {
        Button(title, systemImage: "pencil", action: onEdit)
            .dsCapsule()
    }

    private func levelNameText(_ name: String) -> some View {
        Text(name)
            .dsTextStyle(.itemTitle)
            .foregroundStyle(DSColor.brand)
    }

    @ViewBuilder
    private func levelMeaningText(_ meaning: String?) -> some View {
        if let meaning {
            Text(meaning)
                .dsTextStyle(.meta)
                .foregroundStyle(DSColor.inkSecondary)
        }
    }
}
