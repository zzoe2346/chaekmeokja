import SwiftUI

/// 읽기 전용 감상 칸(SEO-233). 오늘의 문장에서 그때 남긴 울림, 감정, 한 줄 감상을 보이고, 고치기는 문장 상세로 보낸다.
/// 머리는 카드 밖 소제목(`DSSectionHeader`, SEO-252). 감상이 없으면 머리와 내용 없이 카드 안 "감상 남기기" 캡슐 하나만 둔다.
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
        /// 칸 머리. 감상이 없으면 nil.
        public let header: String?
        /// 캡슐 버튼 글자. 감상이 있으면 고치기, 없으면 남기기.
        public let buttonTitle: String
        public let content: Content?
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
            header: content == nil ? nil : title, buttonTitle: content == nil ? emptyTitle : editTitle, content: content
        )
    }

    public var body: some View {
        let parts = parts
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            if let header = parts.header {
                // 머리는 카드 밖 소제목, 옆에 캡슐(SEO-252). 큰 글자에서 한 줄에 안 들어가면 캡슐이 머리 아래로 내려간다.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: DSSpacing.s2) {
                        DSSectionHeader(header)
                        editButton(parts.buttonTitle)
                    }
                    VStack(alignment: .leading, spacing: DSSpacing.s2) {
                        DSSectionHeader(header)
                        editButton(parts.buttonTitle)
                    }
                }
            }
            card(parts)
        }
    }

    /// 감상 카드. 감상이 있으면 내용, 없으면 "감상 남기기" 캡슐 하나. 카드 안에는 머리 글자가 없다.
    private func card(_ parts: Parts) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            if let content = parts.content {
                contentView(content)
            } else {
                editButton(parts.buttonTitle)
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
