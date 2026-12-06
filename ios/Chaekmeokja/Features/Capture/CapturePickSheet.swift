import APIClient
import DesignSystem
import SwiftUI

/// 찍은 직후 고르기 시트. 찾는 중, 고르기, 못 읽음 세 모양이고 버튼은 아래 버튼 자리에 둔다.
struct CapturePickSheet: View {
    let model: CaptureModel
    let pick: CapturePickModel

    /// 위 썸네일 크기. 되짚어 보기 사진 카드와 같은 비율(약 3:4)의 화면 크기 상수다.
    private static let thumbnailSize = CGSize(width: 64, height: 84)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.s4) {
                header
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DSSpacing.s4)
        }
        .background(DSColor.bg)
        .dsAnimation(value: pick.phase)
        .dsAnimation(value: pick.rows)
        .dsAnimation(value: pick.pageRows)
        .sensoryFeedback(.selection, trigger: pick.selectedRanges)
        // 고르는 중에는 버튼으로만 닫는다(고른 것을 남길지 정하게). 찾는 중과 못 읽음은 끌어 내리면 "나중에 고르기".
        .interactiveDismissDisabled(pick.phase == .picking)
        .dsBottomBar(animating: pick.phase) { buttons }
        .task {
            // 사진이 올라가기 전에는 큐만 본다. 올라간 뒤 서버를 다시 부르는 간격은 모델이 `pollAfterMs`로 고른다.
            while !Task.isCancelled {
                await pick.poll()
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    /// 사진 썸네일과 "N번째 사진".
    private var header: some View {
        HStack(spacing: DSSpacing.s3) {
            ZStack {
                DSColor.surfaceSunken
                if let data = pick.image, let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFill()
                }
            }
            .frame(width: Self.thumbnailSize.width, height: Self.thumbnailSize.height)
            .clipShape(.rect(cornerRadius: DSRadius.md))
            .accessibilityHidden(true)
            Text(pick.ordinalText)
                .dsTextStyle(.itemTitle)
                .foregroundStyle(DSColor.ink)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch pick.phase {
        case .finding:
            VStack(spacing: DSSpacing.s3) {
                ProgressView()
                    .controlSize(.large)
                Text(.reviewDigesting)
                    .dsTextStyle(.itemTitle)
                    .foregroundStyle(DSColor.ink)
                Text(.capturePickFindingDetail)
                    .dsTextStyle(.body)
                    .foregroundStyle(DSColor.inkSecondary)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, DSSpacing.s8)
            .accessibilityElement(children: .combine)
            .transition(DSTransition.fade)
        case .picking:
            picking
                .transition(DSTransition.fade)
        case .unreadable:
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                Text(.reviewUnreadableTitle)
                    .dsTextStyle(.itemTitle)
                    .foregroundStyle(DSColor.ink)
                Text(.capturePickUnreadableDetail)
                    .dsTextStyle(.body)
                    .foregroundStyle(DSColor.inkSecondary)
            }
            .accessibilityElement(children: .combine)
            .transition(DSTransition.fade)
        }
    }

    /// 표시한 문장 카드. 되짚어 보기와 같은 줄(`SelectRow`)과 같은 고르기 규칙이다.
    /// 표시한 문장이 없으면 되짚어 보기처럼 처음부터 그 페이지의 전체 문장을 펼친다.
    private var picking: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s3) {
            Text(
                pick.opensPageSentences
                    ? String(localized: .reviewPageSentencesTitle) : String(localized: .reviewMarkedSentencesTitle)
            )
            .dsTextStyle(.itemTitle)
            .foregroundStyle(DSColor.ink)
            recommendSlot
            if pick.isEmpty {
                Text(.capturePickEmpty)
                    .dsTextStyle(.body)
                    .foregroundStyle(DSColor.inkSecondary)
            }
            if pick.opensPageSentences {
                ForEach(pick.pageRows) { row in
                    pageRow(row)
                }
            } else {
                ForEach(pick.rows) { row in
                    selectRow(row)
                }
            }
        }
        .task(id: pick.opensPageSentences) {
            if pick.opensPageSentences { await pick.loadPageSentences() }
        }
    }

    /// 펼친 페이지 문장 한 줄. 누르면 되짚어 보기의 다른 문장 누르기와 같다.
    private func pageRow(_ row: ReviewPageRow) -> some View {
        let texts = row.sentences.map(\.text)
        let isBundle = texts.count > 1
        let copy = SelectRow.Copy(
            selected: nil,
            unselected: nil,
            bundleLabel: isBundle ? String(localized: .reviewBundle(texts.count)) : nil,
            split: String(localized: .reviewSplit),
            cutActionTitles: [],
            tag: isBundle ? nil : row.tag,
            tagIsAI: row.tag == String(localized: .reviewTagRecommended),
            accessibilityLabel: isBundle
                ? String(localized: .reviewBundleAccessibility(texts.count, texts.joined(separator: " "))) : nil,
            placeholder: String(localized: .reviewLoadingSentence)
        )
        return SelectRow(sentences: texts, isSelected: row.isSelected, copy: copy, style: .body) {
            DSMotion.perform(DSMotion.press) { pick.tapSentence(idx: row.range.start) }
        }
    }

    private func selectRow(_ row: ReviewRow) -> some View {
        let parts = pick.sentences(in: row.range)
        let texts =
            row.range.end > row.range.start && parts.count == row.range.end - row.range.start + 1
            ? parts.map(\.text) : [row.text]
        let isBundle = texts.count > 1
        let tag = row.kind == .recommended ? String(localized: .reviewTagRecommended) : nil
        let bundleLabel =
            tag.map { String(localized: .reviewBundleTagged($0, texts.count)) }
            ?? String(localized: .reviewBundle(texts.count))
        let copy = SelectRow.Copy(
            selected: nil,
            unselected: nil,
            bundleLabel: isBundle ? bundleLabel : nil,
            split: String(localized: .reviewSplit),
            cutActionTitles: [],
            tag: isBundle ? nil : tag,
            tagIsAI: tag != nil,
            accessibilityLabel: isBundle
                ? String(localized: .reviewBundleAccessibility(texts.count, texts.joined(separator: " "))) : nil,
            placeholder: String(localized: .reviewLoadingSentence)
        )
        return SelectRow(sentences: texts, isSelected: row.isSelected, copy: copy, style: .body) {
            DSMotion.perform(DSMotion.press) { pick.toggle(row.range) }
        }
    }

    /// AI 추천 자리. 되짚어 보기와 같은 캡슐과 고르는 중 줄.
    @ViewBuilder
    private var recommendSlot: some View {
        switch pick.recommendSlot {
        case .button:
            VStack(alignment: .leading, spacing: DSSpacing.s2) {
                Button {
                    Task { await pick.requestRecommendation() }
                } label: {
                    Label(String(localized: .reviewRecommendButton), systemImage: "sparkles")
                }
                .dsCapsule()
                if let error = pick.recommendError {
                    DSInlineError(error)
                }
            }
        case .pending:
            HStack(spacing: DSSpacing.s2) {
                ProgressView().controlSize(.small)
                Text(.reviewRecommendPending).dsTextStyle(.body).foregroundStyle(DSColor.inkSecondary)
            }
            .padding(.vertical, DSSpacing.s2)
            .accessibilityElement(children: .combine)
        case .notFound:
            Text(.reviewRecommendNotFound)
                .dsTextStyle(.note)
                .foregroundStyle(DSColor.inkSecondary)
        case .hidden:
            EmptyView()
        }
    }

    @ViewBuilder
    private var buttons: some View {
        switch pick.phase {
        case .finding:
            Button(String(localized: .captureNextPage)) { model.pickLater() }
                .dsPrimary(fullWidth: true)
            Button(String(localized: .capturePickLater)) { model.pickLater() }
                .dsText()
        case .picking:
            Button(String(localized: .capturePickNext)) {
                Task { await model.keepPicksAndNext() }
            }
            .dsPrimary(fullWidth: true)
            Button {
                Task { await model.keepPicksAndFinish() }
            } label: {
                Text(.captureDone).frame(maxWidth: .infinity)
            }
            .dsSecondary()
        case .unreadable:
            Button(String(localized: .captureRetake)) { model.retakeFromPick() }
                .dsPrimary(fullWidth: true)
            Button(String(localized: .capturePickLater)) { model.pickLater() }
                .dsText()
        }
    }
}
