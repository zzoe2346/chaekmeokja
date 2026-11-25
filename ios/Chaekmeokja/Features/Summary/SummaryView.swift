import DesignSystem
import SwiftUI

/// 독서 완료 요약(S11, `v2-Summary`). 닫기 버튼은 없고 "확인"이 나가는 길이다.
struct SummaryView: View {
    @State private var model: SummaryModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(model: SummaryModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        VStack(spacing: DSSpacing.s3) {
            if model.phase == .loading {
                // 불러오는 동안은 가운데 로딩만. 확인은 내용과 함께 나타난다.
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: DSSpacing.s3) {
                        content
                    }
                    .padding(.top, DSSpacing.s8)
                }
                .transition(.opacity)
                Button(String(localized: .summaryDismiss)) { model.confirm() }
                    .dsPrimary(fullWidth: true)
                    .padding(.bottom, DSSpacing.s6)
                    .transition(.opacity)
            }
        }
        .animation(.smooth, value: model.phase)
        .padding(.horizontal, DSSpacing.s4)
        .background(DSColor.bg)
        .task { await model.onAppear() }
        .sheet(
            isPresented: Binding(
                get: { model.isNotifyAskPresented },
                set: { if !$0 { Task { await model.declineNotify() } } })
        ) {
            NotifyAskSheet(model: model)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            // 로딩은 body가 가운데에 따로 그린다.
            EmptyView()
        case .failed, .notFound:
            VStack(alignment: .leading, spacing: DSSpacing.s2) {
                Text(model.statusTitle ?? "").font(.headline)
                Button(String(localized: .summaryRetry)) { Task { await model.retry() } }
                    .dsPrimary()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DSSpacing.s4)
            .background(DSColor.warningTint, in: .rect(cornerRadius: DSRadius.lg))
        case .loaded:
            loaded
        }
    }

    @ViewBuilder
    private var loaded: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s1) {
            if let title = model.bookTitle {
                Text(title).font(.subheadline).foregroundStyle(DSColor.inkSecondary)
            }
            Text(model.titleText)
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, DSSpacing.s1)
        .padding(.bottom, DSSpacing.s3)
        statsLayout {
            SummaryStatView(value: model.readTimeText, label: String(localized: .summaryStatReadTime))
            Divider()
            SummaryStatView(value: model.photoCountText, label: String(localized: .summaryStatPhotos))
            Divider()
            SummaryStatView(value: model.savedCountText, label: String(localized: .summaryStatSaved))
        }
        .padding(.vertical, DSSpacing.s4)
        .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
        if model.showsActions {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(.summaryActionsTitle)
                    Spacer()
                    Text(model.actionCountText)
                }
                .font(.footnote.weight(.semibold))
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
                        Text(action.content).font(.headline)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, DSSpacing.s3)
                }
            }
            .padding(.horizontal, DSSpacing.s4)
            .padding(.top, DSSpacing.s3)
            .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
            Text(SummaryModel.actionsFootnote)
                .font(.footnote)
                .foregroundStyle(DSColor.inkSecondary)
                .padding(.horizontal, DSSpacing.s1)
        }
        if let notice = model.permissionNotice {
            Text(notice)
                .font(.footnote)
                .foregroundStyle(DSColor.inkSecondary)
                .padding(.horizontal, DSSpacing.s1)
        }
    }

    /// 숫자 셋. 아주 큰 글자에서는 세 칸이 눌리지 않게 위아래로 쌓는다(H-12).
    private var statsLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: DSSpacing.s3))
            // 값이 줄어들어도 라벨이 같은 선에 서게 아래로 맞춘다(ACT-05).
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: 0))
    }
}

/// 통계 한 칸. 값은 한 줄이고, 칸보다 길면 글자를 줄인다("1시간 16분", ACT-05).
struct SummaryStatView: View {
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: DSSpacing.s1) {
            Text(value)
                .font(.title.bold())
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label).font(.footnote).foregroundStyle(DSColor.inkSecondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
