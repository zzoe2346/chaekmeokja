import APIClient
import DesignSystem
import ImageIO
import SwiftUI

/// 되짚어 보기(S08, `v2-Review*`).
struct ReviewView: View {
    @State private var model: ReviewModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var original: OriginalImage?
    /// 직접 입력 시트. `index`가 있으면 그 자리를 고친다. 자리를 시트와 함께 넘겨야 열 때 값을 놓치지 않는다.
    @State private var manualEdit: ManualEdit?
    @State private var manualText = ""
    @State private var removingManualIndex: Int?
    /// 줄이 생기고 없어질 때. 묶을 때 빠지는 줄은 바로 지워 위 줄로 합쳐지는 글과 겹쳐 보이지 않게 하고,
    /// 나눌 때 새 줄은 흐려지며 드러낸다. 줄 자리와 높이는 `dsAnimation`이 옮긴다(ADR 0039).
    private static let rowTransition = AnyTransition.asymmetric(insertion: DSTransition.fade, removal: .identity)

    /// 온보딩 예시 책에서만 있는 코치마크 5단계.
    private let coach: ReviewCoach?
    /// 안내가 비출 줄이 아래 버튼에 가리면 목록을 끝까지 내린다.
    @State private var scrollPosition = ScrollPosition()

    init(model: ReviewModel, coach: ReviewCoach? = nil) {
        _model = State(initialValue: model)
        self.coach = coach
    }

    var body: some View {
        NavigationStack {
            content
                .dsPhaseTransition(model.shownLoadState)
                // 세션 화면 네 단계(S05, S08, S10, S11)가 같은 배경을 쓴다.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(DSColor.bg)
                .navigationTitle(String(localized: .reviewTitle))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    // 체험 안내 중에는 나가는 길을 두지 않는다. 끝까지 하면 마치기로 나간다.
                    // 예시 책을 못 불러왔을 때만 닫기를 연다.
                    if coach?.allowsClose(loaded: model.loadState == .loaded) ?? true {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .close) { Task { await model.closeReview() } }
                                .accessibilityLabel(String(localized: .reviewClose))
                                .disabled(model.isSaving || model.isCompleting)
                                // 스캔의 "남기고 닫을까요?"는 누른 ✕에서 펼쳐진다(다른 확인창과 같다).
                                .confirmationDialog(
                                    String(localized: .reviewScanCloseTitle), isPresented: $model.showsScanCloseConfirm,
                                    titleVisibility: .visible
                                ) {
                                    Button(String(localized: .reviewScanCloseConfirm)) {
                                        Task { await model.confirmScanClose() }
                                    }
                                    Button(String(localized: .reviewScanCloseKeep), role: .cancel) {}
                                } message: {
                                    Text(.reviewScanCloseMessage)
                                }
                        }
                    }
                }
        }
        .interactiveDismissDisabled()
        .overlay { coachOverlay }
        .onChange(of: coachSignal) { _, signal in
            coach?.observe(
                markedLevel: signal.markedLevel, recommendedSelected: signal.recommendedSelected,
                merged: signal.merged, completing: signal.completing,
                othersExpanded: signal.othersExpanded, otherSelected: signal.otherSelected)
            // 다른 문장을 펼치면 첫 맨 문장이 마치기 버튼 뒤에 놓인다. 펼친 뒤 목록을 끝까지 내린다.
            if coach?.step == .other, signal.othersExpanded, !signal.otherSelected {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(350))
                    DSMotion.perform { scrollPosition.scrollTo(edge: .bottom) }
                }
            }
        }
        // "다른 문장 더 보기" 줄이 마치기 버튼에 붙는다. 그 단계가 되면 목록을 끝까지 내려 떼어 놓는다.
        .onChange(of: coach?.step) { _, step in
            guard step == .other else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(400))
                DSMotion.perform { scrollPosition.scrollTo(edge: .bottom) }
            }
        }
        .task { await model.onAppear() }
        .task {
            // pollAfterMs 간격 다시 부르기. 모델이 시각을 보고 고른다.
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                await model.pollIfDue()
            }
        }
        .onAppear { model.viewDidAppear() }
        .onDisappear { model.onDisappear() }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: Task { await model.sceneBecameActive() }
            case .background: model.sceneDidEnterBackground()
            default: break
            }
        }
        .sheet(item: $manualEdit) { edit in
            ManualInputSheet(model: model, text: $manualText, editingIndex: edit.index) {
                manualEdit = nil
            }
        }
        .fullScreenCover(
            item: Binding(get: { model.capture.map(RetakePresentation.init) }, set: { _ in })
        ) { presentation in
            CaptureView(model: presentation.model)
        }
        .sheet(item: $original) { item in
            ReviewOriginalViewer(model: model, photoId: item.photoId, image: item.image)
        }
    }

    @ViewBuilder
    private var content: some View {
        if model.waitsForChosenComplete {
            // 서랍에서 책을 정해 열어 바로 마치는 동안. 고르기 화면을 거치지 않고 결산으로 간다.
            DSLoadingState()
        } else {
            loadedContent
        }
    }

    @ViewBuilder
    private var loadedContent: some View {
        switch model.loadState {
        case .loading:
            DSLoadingState()
        case .offline:
            // 연결 실패도 다른 실패와 같은 오류 상태(연결 아이콘, 연결 문구, 다시 해 보기)다.
            LoadFailedState(
                title: model.loadMessage ?? "", message: model.loadDetail ?? ErrorText.offline,
                systemImage: "wifi.slash"
            ) { Task { await model.retry() } }
        case .failed:
            LoadFailedState(title: model.loadMessage ?? "", message: model.loadDetail ?? ErrorText.retryLater) {
                Task { await model.retry() }
            }
        case .loaded:
            loaded
        }
    }

    private var loaded: some View {
        VStack(spacing: 0) {
            stepIndicator
            // 사진마다 상태를 보이는 띠. 읽는 중, 못 읽음, 올리는 중 모두 같은 자리다.
            photoStrip
            ScrollView {
                if let empty = model.emptyState {
                    // 넘겨 볼 사진이 없으면 이유와 할 일을 알린다.
                    DSEmptyState(title: empty.title, detail: empty.detail, systemImage: "icloud.and.arrow.up")
                        .padding(.top, DSSpacing.s8)
                } else if let photo = model.current {
                    VStack(alignment: .leading, spacing: DSSpacing.s4) {
                        photoContent(photo)
                    }
                    // 읽는 중 → 문장, 다시 찍은 사진 등록처럼 같은 사진의 상태가 바뀌면 흐려지며 바꾼다.
                    .dsAnimation(value: photo.status)
                    .dsAnimation(value: model.isReplacing(photoId: photo.photoId))
                    .padding(DSSpacing.s4)
                    // 다른 사진으로 넘기면 넘긴 쪽에서 들어온다.
                    .id(photo.photoId)
                    .transition(DSTransition.page(forward: model.movedForward))
                }
            }
            .scrollPosition($scrollPosition)
            // 체험 안내 동안은 손으로 목록을 움직이지 못한다. 정해진 것만 누른다.
            .scrollDisabled(coach?.isActive == true)
            .gesture(
                DragGesture(minimumDistance: 40).onEnded { value in
                    if value.translation.width > 80 { Task { await model.previous() } }
                }
            )
            .accessibilityAction(named: Text(.reviewPreviousPhoto)) { Task { await model.previous() } }
            // 이전·다음(마치기)은 아래 버튼 자리(`DSBottomBar`)에 둔다. 버튼 글이 바뀌면 같이 움직인다.
            .dsBottomBar(
                animating: BarState(
                    next: model.nextButtonText, unreadable: model.showsUnreadableBar, message: model.message,
                    closeWithoutSaving: model.showsCloseWithoutSaving)
            ) {
                bottom
            }
        }
    }

    /// 몇 번째 사진인지 보이는 단계 점(`DSStepIndicator`). VoiceOver는 "2 / 3"처럼 읽는다.
    /// 사진이 많아 점이 한 줄에 다 들어가지 않으면 같은 글("2 / 3")로 보인다.
    @ViewBuilder
    private var stepIndicator: some View {
        // 전의 "1 / 1"처럼 사진이 한 장이어도 보인다.
        if !model.photos.isEmpty {
            ViewThatFits(in: .horizontal) {
                DSStepIndicator(
                    current: model.index, total: model.photos.count, accessibilityText: model.positionText)
                Text(model.positionText)
                    .dsTextStyle(.meta)
                    .monospacedDigit()
                    .foregroundStyle(DSColor.inkSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, DSSpacing.s4)
            .padding(.vertical, DSSpacing.s2)
        }
    }

    /// 맨 위 사진 띠(`PhotoStrip`). 칸을 누르면 지금 사진을 저장하고 그 사진으로 간다.
    @ViewBuilder
    private var photoStrip: some View {
        let cells = model.stripCells
        if !cells.isEmpty {
            let photoIds = Set(cells.compactMap(\.photoId))
            let pickedIds = Set(cells.filter(\.pickedAtCapture).compactMap(\.photoId))
            PhotoStrip(
                items: cells.map { cell in
                    PhotoStripItem(
                        id: cell.id, status: Self.stripStatus(cell.status), isCurrent: cell.isCurrent,
                        isEnabled: cell.isSelectable && !model.isSaving && !model.isCompleting,
                        accessibilityLabel: cell.accessibilityLabel)
                },
                onSelect: { id in Task { await model.select(photoId: id) } },
                thumbnail: { item in
                    if photoIds.contains(item.id) {
                        ReviewThumbnail(model: model, photoId: item.id)
                            .overlay(alignment: .topLeading) {
                                // 찍을 때 문장을 고른 사진. 읽는 값은 칸 라벨이 맡는다.
                                if pickedIds.contains(item.id) { pickedMark }
                            }
                    }
                }
            )
            .padding(.bottom, DSSpacing.s2)
            if let summary = model.capturePickSummary {
                Label(summary, systemImage: "checkmark.circle.fill")
                    .dsTextStyle(.meta)
                    .foregroundStyle(DSColor.inkSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, DSSpacing.s4)
                    .padding(.bottom, DSSpacing.s2)
            }
        }
    }

    /// 사진 칸 왼쪽 위 체크. 찍을 때 고른 사진.
    private var pickedMark: some View {
        Image(systemName: "checkmark.circle.fill")
            .symbolRenderingMode(.palette)
            .foregroundStyle(DSColor.onBrand, DSColor.brand)
            .dsTextStyle(.meta)
            .dynamicTypeSize(.large)
            .padding(DSSpacing.s1)
            .accessibilityHidden(true)
    }

    private static func stripStatus(_ status: ReviewStripStatus) -> PhotoStripStatus {
        switch status {
        case .done: .done
        case .reading: .reading
        case .unreadable: .unreadable
        case .uploading: .uploading
        }
    }

    /// 되짚어 보기 사진 카드의 썸네일. 원본 비율(약 3:4)에 맞춘 크기.
    private static let thumbnailSize = CGSize(width: 64, height: 84)

    private func photoCard(_ photo: ReviewPhoto) -> some View {
        // 탭하면 바로 원본. 쪽수는 원본 아래에서 사진을 보며 고친다.
        PhotoCell(
            pageText: model.pageText(photoId: photo.photoId),
            orderText: String(localized: .reviewPhotoOrder(photo.shotOrder)),
            hint: String(localized: .reviewOpenOriginalHint),
            thumbnailSize: Self.thumbnailSize,
            onTap: { openOriginal(photo.photoId) },
            thumbnail: { ReviewThumbnail(model: model, photoId: photo.photoId) }
        )
    }

    private func openOriginal(_ photoId: String) {
        Task {
            if let data = await model.originalImage(photoId: photoId), let image = UIImage(data: data) {
                original = OriginalImage(photoId: photoId, image: image)
            }
        }
    }

    /// 사진 한 장의 본문. 못 읽은 사진은 흐린 미리보기, 그 밖은 사진 줄과 문장.
    @ViewBuilder
    private func photoContent(_ photo: ReviewPhoto) -> some View {
        if model.isReplacing(photoId: photo.photoId) {
            // 다시 찍은 사진이 등록될 때까지(REV-08).
            photoCard(photo)
            Text(.reviewEmptyUploadingTitle)
                .dsTextStyle(.body)
                .foregroundStyle(DSColor.inkSecondary)
        } else if photo.status == .lowOcr || photo.status == .failed {
            unreadable(photo)
        } else {
            photoCard(photo)
            photoSentences(photo)
        }
    }

    /// 못 읽은 사진(REV-08). 흐린 사진을 크게 보여 이유를 바로 보인다. 할 일은 아래 막대에 둔다.
    private func unreadable(_ photo: ReviewPhoto) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.s3) {
            PagePreview(
                style: .blurred, accessibilityLabel: String(localized: .reviewOpenOriginalHint),
                onTap: { openOriginal(photo.photoId) }
            ) {
                ReviewThumbnail(model: model, photoId: photo.photoId)
            }
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                Text(.reviewUnreadableTitle).dsTextStyle(.itemTitle)
                Text(.reviewUnreadableMessage)
                    .dsTextStyle(.body)
                    .foregroundStyle(DSColor.inkSecondary)
                Text(unreadableMeta(photo))
                    .dsTextStyle(.meta)
                    .foregroundStyle(DSColor.inkSecondary)
            }
            .padding(.horizontal, DSSpacing.s1)
            manualRows(photo)
        }
    }

    private func unreadableMeta(_ photo: ReviewPhoto) -> String {
        guard let page = photo.pageNumber else { return String(localized: .reviewPhotoOrder(photo.shotOrder)) }
        return String(localized: .reviewUnreadableMeta(String(page), photo.shotOrder))
    }

    @ViewBuilder
    private func photoSentences(_ photo: ReviewPhoto) -> some View {
        switch photo.status {
        case .queued, .processing, .registered, .unknown:
            // 읽는 중: 작은 돌림표 한 줄. 다 읽으면 이 자리에 문장이 올라온다.
            DSLoadingRow(String(localized: .reviewDigesting))
        case .lowOcr, .failed:
            // 못 읽은 사진은 `unreadable(_:)`이 그린다.
            EmptyView()
        case .ready:
            VStack(alignment: .leading, spacing: DSSpacing.s3) {
                if model.isShowingOtherSentences {
                    otherSentenceList
                } else if model.opensPageSentences {
                    // 표시도 추천도 없는 사진: 누르지 않아도 그 페이지의 전체 문장을 펼친 채로 고른다.
                    // AI 추천은 그대로 받을 수 있고, 추천이 오면 추천 줄과 펼침 줄 모양으로 돌아간다.
                    Text(.reviewPageSentencesTitle).dsTextStyle(.itemTitle)
                    recommendSlot
                    if model.otherSentences.isEmpty {
                        DSLoadingRow(String(localized: .reviewLoadingSentence))
                    }
                    pageSentenceRows
                } else {
                    Text(
                        model.showsKeySentences
                            ? String(localized: .reviewKeySentencesTitle)
                            : String(localized: .reviewMarkedSentencesTitle)
                    ).dsTextStyle(.itemTitle)
                    // AI 추천 자리. 누를 때만 고른다. 고르는 동안 한 줄, 도착하면 흐려지며 사라지고 카드가 차례로 나타난다.
                    recommendSlot
                    let rows = model.rows
                    if rows.isEmpty && model.recommendSlot != .pending {
                        // 표시도 추천도 없는 페이지. 제목 아래가 비지 않게 갈 길을 알린다.
                        Text(
                            photo.otherSentenceCount > 0
                                ? String(localized: .reviewNoRowsPickOthers)
                                : String(localized: .reviewNoRowsTypeManually)
                        )
                        .dsTextStyle(.body)
                        .foregroundStyle(DSColor.inkSecondary)
                    }
                    // 줄 이름은 첫 문장 번호. 나누거나 이어도 위 줄은 같은 줄로 남아 늘고 준다.
                    ForEach(Array(rows.enumerated()), id: \.element.range.start) { offset, row in
                        VStack(alignment: .leading, spacing: 0) {
                            if offset > 0 {
                                joinSlot(
                                    rows[offset - 1].range, leftSelected: rows[offset - 1].isSelected, row.range,
                                    rightSelected: row.isSelected, spacing: DSSpacing.s3
                                )
                                .coachAnchor(coach, offset == 1 ? .merge : nil)
                            }
                            rowView(row)
                                .coachAnchor(
                                    coach, row.kind == .marked ? .marked : row.kind == .recommended ? .ai : nil)
                            // 고른 줄 아래 울림 단계 버튼(시안 G). 누르기만 하고 끌지 않는다.
                            if row.isSelected {
                                ReviewLevelStars(selection: model.level(for: row.range)) { level in
                                    model.setLevel(level, for: row.range)
                                }
                                .padding(.top, DSSpacing.s2)
                                .coachAnchor(coach, row.kind == .marked ? .stars : nil)
                                .transition(DSTransition.reveal)
                            }
                        }
                        .transition(Self.rowTransition)
                    }
                    // 목록 끝 펼침 줄. 펴면 "이 페이지의 문장" 목록과 "접기".
                    if photo.otherSentenceCount > 0 {
                        DSDisclosureRow(
                            String(localized: .reviewOtherSentences(photo.otherSentenceCount)), isExpanded: false
                        ) {
                            Task { await model.showOtherSentences() }
                        }
                        .dsTextStyle(.body)
                        .coachAnchor(coach, .others)
                    }
                }
                manualRows(photo)
                manualInputButton
            }
            // 체크, 묶기, 나누기, 펼치기를 같은 곡선 하나로 옮긴다. 함께 바뀌어도 곡선이 같아 한 번만 움직인다.
            .dsAnimation(value: model.rows)
            .dsAnimation(value: model.pageRows)
            .dsAnimation(value: model.isShowingOtherSentences)
            .dsAnimation(value: model.recommendSlot)
            .dsAnimation(value: model.recommendError)
            .dsAnimation(value: model.opensPageSentences)
            .sensoryFeedback(.selection, trigger: model.selection(photoId: photo.photoId)?.ranges)
            // 나갔다 다시 들어오면 고른 다른 문장의 글이 없다. 문장을 받아 채운다.
            .task(id: "\(photo.photoId)-\(model.needsSentenceTexts)") {
                if model.needsSentenceTexts { await model.loadSentences() }
            }
            // 막 도착한 추천 카드를 하나씩 드러낸다.
            .task(id: model.revealingPhotoId) { await model.revealArrivedRecommendations() }
            // 표시 없는 사진은 펼칠 문장을 바로 받는다.
            .task(id: "\(photo.photoId)-open-\(model.opensPageSentences)") {
                if model.opensPageSentences { await model.loadSentences() }
            }
        }
    }

    /// 문장 목록 위 AI 추천 자리: 받기 버튼, 고르는 중 줄, 찾지 못함 글자, 받기 실패 문구.
    @ViewBuilder
    private var recommendSlot: some View {
        switch model.recommendSlot {
        case .button:
            VStack(alignment: .leading, spacing: DSSpacing.s2) {
                Button {
                    Task { await model.requestRecommendation() }
                } label: {
                    Label(String(localized: .reviewRecommendButton), systemImage: "sparkles")
                }
                .dsCapsule()
                if let error = model.recommendError {
                    DSInlineError(error)
                }
            }
            .transition(DSTransition.fade)
        case .pending:
            recommendPendingRow
                .transition(DSTransition.fade)
        case .notFound:
            Text(.reviewRecommendNotFound)
                .dsTextStyle(.note)
                .foregroundStyle(DSColor.inkSecondary)
                .transition(DSTransition.fade)
        case .hidden:
            EmptyView()
        }
    }

    /// AI 추천을 고르는 중인 자리 표시 줄. 읽는 중 줄과 같은 모양(작은 돌림표와 글자).
    private var recommendPendingRow: some View {
        DSLoadingRow(String(localized: .reviewRecommendPending))
    }

    private func editManualText(at index: Int, _ text: String) {
        manualText = text
        manualEdit = ManualEdit(index: index)
    }

    private func startManualInput() {
        manualText = ""
        manualEdit = ManualEdit(index: nil)
    }

    /// 본문 안 "직접 입력하기"는 옅은 캡슐.
    private var manualInputButton: some View {
        Button {
            startManualInput()
        } label: {
            Label(String(localized: .reviewManualInput), systemImage: "square.and.pencil")
        }
        .dsCapsule()
        .disabled(!model.canAddManualText)
    }

    @ViewBuilder
    private func manualRows(_ photo: ReviewPhoto) -> some View {
        let texts = model.selection(photoId: photo.photoId)?.manualTexts ?? []
        ForEach(Array(texts.enumerated()), id: \.offset) { offset, text in
            // 직접 쓴 문장은 체크를 끌 수 없다. 탭하면 고치기와 지우기 메뉴.
            // 옆으로 밀기는 이전 사진 넘기기와 겹쳐 쓰지 않는다.
            Menu {
                Button(String(localized: .reviewEdit), systemImage: "pencil") { editManualText(at: offset, text) }
                Button(String(localized: .reviewDelete), systemImage: "trash", role: .destructive) {
                    removingManualIndex = offset
                }
            } label: {
                SelectRow(
                    sentences: [text], isSelected: true,
                    copy: SelectRow.Copy(
                        selected: nil, unselected: nil, bundleLabel: nil, split: String(localized: .reviewSplit),
                        tag: String(localized: .reviewTagManual)),
                    onToggle: nil)
            }
            .buttonStyle(.plain)
            .alert(
                String(localized: .reviewDeleteManualConfirm),
                isPresented: Binding(
                    get: { removingManualIndex == offset }, set: { if !$0 { removingManualIndex = nil } })
            ) {
                Button(String(localized: .reviewCancel), role: .cancel) { removingManualIndex = nil }
                Button(String(localized: .reviewDelete), role: .destructive) {
                    model.removeManualText(at: offset)
                    removingManualIndex = nil
                }
            } message: {
                Text(.reviewDeletePhotoBody)
            }
            .accessibilityAddTraits(.isSelected)
            .accessibilityHint(String(localized: .reviewManualRowHint))
            .accessibilityAction(named: Text(.reviewDelete)) { removingManualIndex = offset }
            ReviewLevelStars(selection: model.level(manualIndex: offset)) { level in
                model.setLevel(level, manualIndex: offset)
            }
        }
    }

    /// 접힌 목록 줄. 묶음이면 문장마다 줄을 바꾸고 문장 사이에 가위를 둔다.
    @ViewBuilder
    private func rowView(_ row: ReviewRow) -> some View {
        let parts = model.sentences(in: row.range)
        let tag = row.kind == .recommended ? String(localized: .reviewTagRecommended) : nil
        let style: SentenceStyle = model.showsKeySentences ? .sentence : .body
        if row.range.end > row.range.start, parts.count == row.range.end - row.range.start + 1 {
            selectRow(
                range: row.range, texts: parts.map(\.text), boundaries: parts.dropLast().map(\.idx),
                isSelected: row.isSelected, tag: tag, style: style
            ) { model.toggle(row.range) }
        } else {
            selectRow(
                range: row.range, texts: [row.text], boundaries: [], isSelected: row.isSelected, tag: tag, style: style
            ) { model.toggle(row.range) }
            // 묶음 문장을 받아야 문장마다 줄을 나눠 보일 수 있다.
            .task(id: row.range.end > row.range.start) {
                if row.range.end > row.range.start { await model.loadSentences() }
            }
        }
    }

    /// 고르는 줄 하나(DS `SelectRow`). 문장 사이 칸은 고른 묶음이면 그 자리에서 나누고, 아니면 묶음을 고른다.
    private func selectRow(
        range: ReviewRange, texts: [String], boundaries: [Int], isSelected: Bool, tag: String?,
        style: SentenceStyle, onToggle: @escaping () -> Void
    ) -> some View {
        let isBundle = texts.count > 1
        let bundleLabel =
            tag.map { String(localized: .reviewBundleTagged($0, texts.count)) }
            ?? String(localized: .reviewBundle(texts.count))
        let copy = SelectRow.Copy(
            selected: nil,
            unselected: nil,
            bundleLabel: isBundle ? bundleLabel : nil,
            split: String(localized: .reviewSplit),
            cutActionTitles: isSelected ? boundaries.indices.map { String(localized: .reviewCutAfter($0 + 1)) } : [],
            tag: isBundle ? nil : tag,
            // 추천 문장은 AI(LLM 순위)가 골랐다. 꼬리표 왼쪽에 "AI" 딱지를 단다.
            tagIsAI: tag == String(localized: .reviewTagRecommended),
            accessibilityLabel: isBundle
                ? String(localized: .reviewBundleAccessibility(texts.count, texts.joined(separator: " "))) : nil,
            placeholder: String(localized: .reviewLoadingSentence)
        )
        return SelectRow(
            sentences: texts, isSelected: isSelected, copy: copy, style: style, onToggle: onToggle,
            onCut: { gap in
                switch ReviewCutTap.action(isSelected: isSelected) {
                case .cut: model.cut(range, after: boundaries[gap])
                case .toggle: onToggle()
                }
            },
            // 체험 안내의 나누기 단계가 손가락을 둘 자리.
            onFirstCutFrame: coach.map { coach in { coach.setFrame($0, for: .cut) } })
    }

    /// "묶기" 칸은 늘 두고 높이만 바꾼다. 따로 생기면 아래 줄이 내려오기 전에 제자리에 먼저 나타나 겹친다.
    private func joinSlot(
        _ left: ReviewRange, leftSelected: Bool, _ right: ReviewRange, rightSelected: Bool, spacing: CGFloat
    ) -> some View {
        let shows = ReviewJoin.shows(left: left, leftSelected: leftSelected, right: right, rightSelected: rightSelected)
        return joinButton(left, right)
            // 보일 때는 버튼 높이(최소 44)를 따른다. 큰 글자에서 잘리지 않게.
            .frame(height: shows ? nil : 0)
            .clipped()
            .opacity(shows ? 1 : 0)
            .padding(.bottom, shows ? spacing : 0)
            .allowsHitTesting(shows)
            .accessibilityHidden(!shows)
    }

    /// 바로 붙은 두 선택 줄을 한 묶음으로 묶는다. 바탕과 테두리는 나누기 캡슐과 같다.
    private func joinButton(_ left: ReviewRange, _ right: ReviewRange) -> some View {
        Button {
            model.join(left, right)
        } label: {
            Label(String(localized: .reviewMerge), systemImage: "link")
                .dsTextStyle(.sectionTitle)
                .foregroundStyle(DSColor.brand)
                .padding(.horizontal, DSSpacing.s3)
                .padding(.vertical, DSSpacing.s1)
                .background(DSColor.surface, in: Capsule())
                .overlay(Capsule().stroke(DSColor.brand, lineWidth: 1))
                .frame(minHeight: DSSpacing.tapMin)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }

    /// 다른 문장(S09, `v2-ReviewMore`). 고른 이웃 문장은 접힌 목록처럼 한 줄로 묶는다.
    private var otherSentenceList: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            HStack {
                Text(.reviewPageSentencesTitle).dsTextStyle(.itemTitle)
                Spacer()
                Button(String(localized: .reviewCollapse)) { model.hideOtherSentences() }
                    .dsTextStyle(.body)
                    .dsText()
            }
            pageSentenceRows
        }
    }

    /// 펼친 페이지 문장 줄. 다른 문장 목록과 표시 없는 사진의 처음 펼친 목록이 같이 쓴다.
    private var pageSentenceRows: some View {
        let rows = model.pageRows
        // 코치마크 맨 문장 단계가 비출 줄: 표시도 추천도 없는 첫 줄.
        let firstPlain = rows.firstIndex { !$0.isSelected && $0.tag == nil }
        return VStack(alignment: .leading, spacing: DSSpacing.s2) {
            ForEach(Array(rows.enumerated()), id: \.element.range.start) { offset, row in
                VStack(alignment: .leading, spacing: 0) {
                    if offset > 0 {
                        joinSlot(
                            rows[offset - 1].range, leftSelected: rows[offset - 1].isSelected, row.range,
                            rightSelected: row.isSelected, spacing: DSSpacing.s2)
                    }
                    selectRow(
                        range: row.range, texts: row.sentences.map(\.text),
                        boundaries: row.sentences.dropLast().map(\.idx), isSelected: row.isSelected, tag: row.tag,
                        style: .body
                    ) { model.tapSentence(idx: row.range.start) }
                    .coachAnchor(coach, offset == firstPlain ? .other : nil)
                    // 펼친 목록에서도 고른 줄 아래 울림 단계 버튼. 접힌 목록과 같은 값을 쓴다.
                    if row.isSelected {
                        ReviewLevelStars(selection: model.level(for: row.range)) { level in
                            model.setLevel(level, for: row.range)
                        }
                        .padding(.top, DSSpacing.s2)
                        .transition(DSTransition.reveal)
                    }
                }
                .transition(Self.rowTransition)
            }
        }
    }

    private var bottom: some View {
        Group {
            if let message = model.message {
                DSInlineError(message, alignment: .center)
            }
            // ✕ 저장이 실패했을 때. 어느 막대에서든 보인다.
            if model.showsCloseWithoutSaving {
                Button(String(localized: .reviewCloseWithoutSaving)) { model.closeWithoutSaving() }
                    .dsSecondary()
            }
            if model.showsUnreadableBar {
                unreadableBar
            } else {
                stepBar
            }
        }
    }

    /// 못 읽은 사진의 아래 막대. 주 버튼은 "다시 찍기" 하나, 고를 것은 글자 버튼으로.
    @ViewBuilder
    private var unreadableBar: some View {
        let busy = model.isSaving || model.isCompleting
        Button(String(localized: .reviewRetake)) { model.retake() }
            .dsPrimary(fullWidth: true)
            .disabled(busy)
        // 아주 큰 글자에서는 두 글자 버튼을 위아래로 둔다(한 줄에 두면 버튼 글자가 쪼개진다).
        let choices =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: DSSpacing.s2)) : AnyLayout(HStackLayout(spacing: DSSpacing.s6))
        choices {
            Button(String(localized: .reviewManualInput)) { startManualInput() }
                .dsText()
                .disabled(busy || !model.canAddManualText)
            Button(String(localized: .reviewSkip)) { Task { await model.skip() } }
                .dsText()
                .disabled(busy)
        }
        .frame(maxWidth: .infinity)
    }

    /// 평소 아래 막대. 이전 + 다음 사진(마지막이면 마치기).
    @ViewBuilder
    private var stepBar: some View {
        Group {
            if let hint = model.completeHint, model.isLastStep {
                DSBottomBarNote(hint)
            }
            HStack(spacing: DSSpacing.s2) {
                // 밀어 넘기기만으로는 앞 사진을 찾기 어렵다. 보이는 버튼도 둔다.
                if model.index > 0 {
                    Button(String(localized: .reviewPrevious)) { Task { await model.previous() } }
                        .dsSecondary()
                        .disabled(model.isSaving || model.isCompleting)
                }
                Button {
                    Task { await model.next() }
                } label: {
                    Text(model.nextButtonText)
                        .contentTransition(.numericText())
                        .frame(maxWidth: .infinity)
                }
                .dsPrimary()
                .disabled(
                    model.isSaving || model.isCompleting
                        || (model.isLastStep && !model.canComplete && !model.isPractice)
                )
                .coachAnchor(coach, .done)
            }
        }
    }

    // MARK: 코치마크(온보딩 예시 책)

    /// 코치마크가 보는 화면 상태. 바뀔 때마다 단계를 넘길지 본다.
    private var coachSignal: CoachSignal {
        guard coach != nil else { return CoachSignal() }
        let marked = model.rows.first { $0.kind == .marked }
        let recommended = model.rows.first { $0.kind == .recommended }
        return CoachSignal(
            markedLevel: marked.flatMap { model.level(for: $0.range) },
            recommendedSelected: recommended?.isSelected ?? false,
            merged: model.rows.contains { $0.isSelected && $0.range.end > $0.range.start },
            completing: model.isCompleting,
            othersExpanded: model.isShowingOtherSentences,
            otherSelected: model.pageRows.contains { $0.isSelected && $0.tag == nil })
    }

    @ViewBuilder
    private var coachOverlay: some View {
        if let coach, let step = coach.step, !coach.isShowingResult, model.loadState == .loaded {
            DSCoachMark(
                hole: coach.hole,
                holeMode: step == .marked || step == .split || step == .merge ? .intercept : .passThrough,
                onHoleTap: {
                    if step == .split {
                        // 묶은 카드 어디를 눌러도 나눈다. 체크가 풀리지 않게.
                        if let row = model.rows.first(where: { $0.isSelected && $0.range.end > $0.range.start }) {
                            model.cut(row.range, after: row.range.start)
                        }
                    } else if step == .merge {
                        // 비춘 곳 어디를 눌러도 묶는다. 체크나 별이 바뀌지 않게.
                        if let marked = model.rows.first(where: { $0.kind == .marked }),
                            let recommended = model.rows.first(where: { $0.kind == .recommended })
                        {
                            model.join(marked.range, recommended.range)
                        }
                    } else {
                        coach.tappedMarked()
                    }
                },
                tapPoint: coach.tapPoint,
                tipEdge: coach.tipEdge
            ) {
                DSCoachTip(
                    step: coachStepText(step.number, ReviewCoach.Step.total),
                    title: step.title, message: coach.message ?? step.message,
                    skipTitle: nil
                ) {
                    EmptyView()
                }
            }
            .transition(DSTransition.fade)
        } else if let coach, coach.isShowingResult {
            // 결과를 보이는 동안에도 다른 곳은 눌리지 않게 막는다.
            Color.clear.contentShape(.rect).ignoresSafeArea()
        }
    }
}

/// 코치마크가 보는 되짚어 보기 상태.
private struct CoachSignal: Equatable {
    var markedLevel: Int?
    var recommendedSelected = false
    var merged = false
    var completing = false
    var othersExpanded = false
    var otherSelected = false
}

extension View {
    /// 코치마크가 비출 자리를 알린다. `anchor`가 nil이면 아무것도 하지 않는다.
    fileprivate func coachAnchor(_ coach: ReviewCoach?, _ anchor: ReviewCoach.Anchor?) -> some View {
        onGeometryChange(for: CGRect.self) {
            $0.frame(in: .global)
        } action: { frame in
            if let coach, let anchor { coach.setFrame(frame, for: anchor) }
        }
    }
}

/// 아래 막대가 바뀌는 값. 버튼 글이나 배치가 바뀌면 같이 움직인다.
private struct BarState: Equatable {
    let next: String
    let unreadable: Bool
    /// 실패 한 줄과 "저장하지 않고 닫기"도 막대 안에서 흐려지며 나타난다.
    let message: String?
    let closeWithoutSaving: Bool
}

/// 기기 사진이 있으면 그것, 없으면 원본을 받아 쓴다.
private struct ReviewThumbnail: View {
    let model: ReviewModel
    let photoId: String
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            DSColor.surfaceSunken
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            }
        }
        // 회색 칸에서 사진으로 흐려지며 바꾼다(`BookCover`와 같다).
        .dsAnimation(value: image != nil)
        .task(id: "\(photoId)-\(model.isReplacing(photoId: photoId))") {
            // 원본을 그대로 풀지 않고 작게 줄여 푼다(메모리). 다시 찍은 사진이 있으면 그것.
            var url = model.replacementImageURL(photoId: photoId)
            if url == nil { url = await model.localImageURL(photoId: photoId) }
            if let url {
                image = Self.thumbnail(CGImageSourceCreateWithURL(url as CFURL, nil))
            } else if let data = await model.originalImage(photoId: photoId) {
                image = Self.thumbnail(CGImageSourceCreateWithData(data as CFData, nil))
            }
        }
    }
}

extension ReviewThumbnail {
    /// 카드 크기의 몇 배면 충분하다. 화면 크기 상수다.
    static let thumbnailPixels = 300

    static func thumbnail(_ source: CGImageSource?) -> UIImage? {
        guard let source else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: thumbnailPixels,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

private struct OriginalImage: Identifiable {
    let id = UUID()
    let photoId: String
    let image: UIImage
}

/// 원본 보기(REV-07). 확대 보기(`ZoomableImage`). 아래 바에서 쪽수를 고친다.
private struct ReviewOriginalViewer: View {
    let model: ReviewModel
    let photoId: String
    let image: UIImage
    @Environment(\.dismiss) private var dismiss
    @State private var isZoomed = false
    @State private var pageText = ""
    @State private var isSaving = false
    @FocusState private var isEditingPage: Bool

    private var savedPageText: String {
        model.photos.first { $0.photoId == photoId }?.pageNumber.map(String.init) ?? ""
    }

    private var canSave: Bool {
        !isSaving && pageText != savedPageText && ReviewModel.isValidPageNumber(pageText)
    }

    var body: some View {
        NavigationStack {
            ZoomableImage(image: image, isZoomed: $isZoomed)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(DSColor.camera)
                .onTapGesture { isEditingPage = false }
                // 쪽수 고치기는 아래 버튼 자리(`DSBottomBar`)에 둔다.
                .dsBottomBar(animating: model.pageSaveError) { pageBar }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { dismiss() }
                            .accessibilityLabel(String(localized: .reviewClose))
                    }
                }
        }
        // 키운 채 끌면 사진을 옮긴다. 시트가 닫히지 않게 한다.
        .interactiveDismissDisabled(isZoomed)
        // 바탕이 늘 검정이라 닫기, 쪽수 바, 오류 문구를 다크 값으로 그린다.
        .environment(\.colorScheme, .dark)
        .onAppear {
            pageText = savedPageText
            model.clearPageSaveError()
        }
    }

    @ViewBuilder
    private var pageBar: some View {
        if let error = model.pageSaveError {
            DSInlineError(error, alignment: .center)
        }
        pageField
    }

    private var pageField: some View {
        HStack(spacing: DSSpacing.s3) {
            Text(.reviewPageLabel).dsTextStyle(.body)
            TextField(String(localized: .reviewPageEmpty), text: $pageText)
                .keyboardType(.numberPad)
                .focused($isEditingPage)
                .multilineTextAlignment(.center)
                .frame(width: 88, height: 36)
                .background(DSColor.surfaceSunken, in: .rect(cornerRadius: DSRadius.sm))
                // 칸 위아래 넓힌 곳을 눌러도 입력을 시작한다.
                .minTapTarget(height: 36)
                .onTapGesture { isEditingPage = true }
                .accessibilityLabel(String(localized: .reviewPageLabel))
            Spacer()
            Button(String(localized: .reviewSave)) {
                let text = pageText
                isSaving = true
                Task {
                    await model.changePageNumber(photoId: photoId, text: text)
                    isSaving = false
                    if savedPageText == text.trimmingCharacters(in: .whitespaces) { isEditingPage = false }
                }
            }
            .dsGlass(prominent: true)
            .disabled(!canSave)
        }
        .padding(.horizontal, DSSpacing.s4)
        .padding(.vertical, DSSpacing.s3)
        .glassEffect(in: .rect(cornerRadius: DSRadius.lg))
    }
}

/// 직접 입력(REV-10, `v2-ManualInput`). 위는 원본, 아래는 여러 줄 입력.
private struct ManualEdit: Identifiable {
    let id = UUID()
    var index: Int?
}

private struct ManualInputSheet: View {
    let model: ReviewModel
    @Binding var text: String
    /// 고치는 직접 쓴 문장 자리. nil이면 새로 쓰기.
    var editingIndex: Int?
    let onDone: () -> Void
    @State private var image: UIImage?
    @State private var isConfirmingDelete = false
    @State private var initialText: String?
    @State private var isConfirmingDiscard = false

    /// 열 때와 글이 달라졌으면 그냥 닫히지 않게 한다.
    private var isDirty: Bool { initialText.map { $0 != text } ?? false }

    var body: some View {
        NavigationStack {
            VStack(spacing: DSSpacing.s3) {
                if let image {
                    ScrollView([.horizontal, .vertical]) {
                        Image(uiImage: image).resizable().scaledToFit()
                    }
                    .frame(maxHeight: 280)
                }
                TextEditor(text: $text)
                    .frame(minHeight: 120)
                    .padding(DSSpacing.s2)
                    .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.md))
            }
            // 원본이 늦게 오면 흐려지며 나타나고 입력칸은 밀려 내려간다.
            .dsAnimation(value: image != nil)
            .padding(DSSpacing.s4)
            .navigationTitle(
                editingIndex == nil ? String(localized: .reviewTagManual) : String(localized: .reviewEditTitle)
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: .reviewCancel)) {
                        if isDirty { isConfirmingDiscard = true } else { onDone() }
                    }
                    .confirmationDialog(String(localized: .reviewDiscardTitle), isPresented: $isConfirmingDiscard) {
                        Button(String(localized: .reviewDiscardConfirm), role: .destructive, action: onDone)
                        Button(String(localized: .reviewKeepEditing), role: .cancel) {}
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: .reviewSave), role: .confirm) {
                        if let editingIndex {
                            model.updateManualText(at: editingIndex, text)
                        } else {
                            model.addManualText(text)
                        }
                        onDone()
                    }
                    .disabled(!model.canSaveManualText(text))
                }
                if let editingIndex {
                    ToolbarItem(placement: .bottomBar) {
                        Button(String(localized: .reviewDeleteManual), role: .destructive) { isConfirmingDelete = true }
                            .alert(String(localized: .reviewDeleteManualConfirm), isPresented: $isConfirmingDelete) {
                                Button(String(localized: .reviewCancel), role: .cancel) {}
                                Button(String(localized: .reviewDelete), role: .destructive) {
                                    model.removeManualText(at: editingIndex)
                                    onDone()
                                }
                            } message: {
                                Text(.reviewDeletePhotoBody)
                            }
                    }
                }
            }
        }
        .interactiveDismissDisabled(isDirty)
        .onAppear { if initialText == nil { initialText = text } }
        .task {
            guard let photoId = model.current?.photoId,
                let data = await model.originalImage(photoId: photoId)
            else { return }
            image = UIImage(data: data)
        }
    }
}

/// 떠 있는 다시 찍기 화면 하나.
private struct RetakePresentation: Identifiable {
    let model: CaptureModel
    var id: ObjectIdentifier { ObjectIdentifier(model) }
}

/// 고른 문장 아래 울림 단계 버튼 다섯 개(시안 G). 버튼 위에 단계만큼 별. 같은 버튼을 다시 누르면 지운다(모델이 정한다).
/// 다섯 단계 모두 같은 색이다.
private struct ReviewLevelStars: View {
    let selection: Int?
    let onSelect: (Int) -> Void

    var body: some View {
        DSStarRating(
            levels: FeelingCopy.levels, selection: selection,
            accessibilityLabel: String(localized: .feelingRatingTitle)
        ) { onSelect($0) }
    }
}
