import DesignSystem
import SwiftUI

/// 독서 완료 요약(S11, `v2-Summary`). 닫기 버튼은 없고 "마치기"가 나가는 길이다.
struct SummaryView: View {
    @State private var model: SummaryModel

    init(model: SummaryModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        Group {
            if model.phase == .loading {
                // 불러오는 동안은 가운데 로딩만. 확인은 내용과 함께 나타난다.
                DSLoadingState()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: DSSpacing.s3) {
                        content
                    }
                    .padding(.horizontal, DSSpacing.s4)
                    .padding(.top, DSSpacing.s8)
                }
                // 나가는 길("닫기")은 아래 버튼 자리(`DSBottomBar`)에 둔다.
                .dsBottomBar {
                    Button(SummaryModel.confirmTitle) { model.confirm() }
                        .dsPrimary(fullWidth: true)
                }
                .transition(.opacity)
            }
        }
        .dsPhaseTransition(model.phase)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DSColor.bg)
        .task { await model.onAppear() }
        // 요약이 처음 뜰 때 한 번(SEO-232).
        .sensoryFeedback(.success, trigger: model.successFeedbackCount) { _, new in new > 0 }
        // 요약의 "닫기"로 뜨는 끝 시트 하나(감상 → 알림 묻기, SEO-208). 아래로 밀어 닫으면 닫기와 같고,
        // 세션 화면은 시트가 다 닫힌 뒤 닫는다(ADR 0039).
        .sheet(
            isPresented: Binding(
                get: { model.isEndSheetPresented },
                set: { if !$0 { Task { await model.dismissEndSheet() } } }),
            onDismiss: model.endSheetDidDismiss
        ) {
            SessionEndSheet(model: model)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            // 로딩은 body가 가운데에 따로 그린다.
            EmptyView()
        case .failed, .notFound:
            LoadFailedState(title: model.statusTitle ?? "") { Task { await model.retry() } }
        case .loaded:
            loaded
        }
    }

    @ViewBuilder
    private var loaded: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s3) {
            if let title = model.bookTitle, let paletteIndex = model.bookPaletteIndex {
                // 책 칩은 그 책 색 면(SEO-232).
                StatusChip(title, tone: .onBook)
                    .lineLimit(1)
                    .background(BookCoverPalette.color(at: paletteIndex), in: .capsule)
            }
            VStack(alignment: .leading, spacing: 0) {
                if let lead = model.titleLeadText {
                    Text(lead)
                }
                Text(model.titleText)
            }
            .dsTextStyle(.brandTitle)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, DSSpacing.s1)
        .padding(.bottom, DSSpacing.s3)
        // 숫자 칸 셋(SEO-232). 칸은 여기서 놓고, 칸 사이 줄과 큰 글자의 세로 쌓기는 `StatLine`이 맡는다.
        StatLine(cells: {
            ForEach(model.stats, id: \.label) { item in
                StatLine.Cell(item)
            }
        })
        .padding(.vertical, DSSpacing.s4)
        .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
        .dsCardShadow()
        if model.showsRecentSentences {
            recentSentences
        }
        if model.showsActions {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(.summaryActionsTitle)
                    Spacer()
                    Text(model.actionCountText)
                }
                .dsTextStyle(.sectionTitle)
                .foregroundStyle(DSColor.inkSecondary)
                .padding(.bottom, DSSpacing.s1)
                ForEach(model.actions, id: \.id) { action in
                    HStack(alignment: .top, spacing: DSSpacing.s3) {
                        // 요약은 읽기만 한다. 빈 동그라미는 체크할 수 있어 보여 점으로 둔다(QA8-04).
                        Circle()
                            .fill(DSColor.brand)
                            .frame(width: 6, height: 6)
                            .padding(.top, DSSpacing.s2)
                            .accessibilityHidden(true)
                        Text(action.content).dsTextStyle(.itemTitle)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, DSSpacing.s3)
                }
            }
            .padding(.horizontal, DSSpacing.s4)
            .padding(.top, DSSpacing.s3)
            .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
            .dsCardShadow()
            Text(SummaryModel.actionsFootnote)
                .dsTextStyle(.note)
                .foregroundStyle(DSColor.inkSecondary)
                .padding(.horizontal, DSSpacing.s1)
        }
        if let notice = model.permissionNotice {
            Text(notice)
                .dsTextStyle(.note)
                .foregroundStyle(DSColor.inkSecondary)
                .padding(.horizontal, DSSpacing.s1)
        }
    }

    /// "방금 남긴 문장"(SEO-232). 감상 시트용으로 받은 문장을 읽기만 한다.
    private var recentSentences: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s1) {
            Text(SummaryModel.recentSentencesTitle)
                .dsTextStyle(.sectionTitle)
                .foregroundStyle(DSColor.inkSecondary)
                .padding(.horizontal, DSSpacing.s1)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(model.recentSentences.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { Divider() }
                    SentenceRow(text: item.text, source: model.pageText(item))
                        .padding(.vertical, DSSpacing.s2)
                }
            }
            .padding(.horizontal, DSSpacing.s4)
            .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
            .dsCardShadow()
        }
        .padding(.top, DSSpacing.s3)
    }
}
