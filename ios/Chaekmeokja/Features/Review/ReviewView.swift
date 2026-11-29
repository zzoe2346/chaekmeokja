import APIClient
import DesignSystem
import ImageIO
import SwiftUI

/// 되짚어 보기(S08, `v2-Review*`).
struct ReviewView: View {
    @State private var model: ReviewModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var original: OriginalImage?
    /// 직접 입력 시트. `index`가 있으면 그 자리를 고친다. 자리를 시트와 함께 넘겨야 열 때 값을 놓치지 않는다.
    @State private var manualEdit: ManualEdit?
    @State private var manualText = ""
    @State private var removingManualIndex: Int?
    /// 줄이 생기고 없어질 때. 묶을 때 빠지는 줄은 바로 지워 위 줄로 합쳐지는 글과 겹쳐 보이지 않게 하고,
    /// 나눌 때 새 줄은 흐려지며 드러낸다. 줄 자리와 높이는 `dsAnimation`이 옮긴다(ADR 0039).
    private static let rowTransition = AnyTransition.asymmetric(insertion: DSTransition.fade, removal: .identity)

    init(model: ReviewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            content
                .dsPhaseTransition(model.loadState)
                // 세션 화면 네 단계(S05, S08, S10, S11)가 같은 배경을 쓴다.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(DSColor.bg)
                .navigationTitle(String(localized: .reviewTitle))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { Task { await model.closeReview() } }
                            .accessibilityLabel(String(localized: .reviewClose))
                            .disabled(model.isSaving || model.isCompleting)
                    }
                }
        }
        .interactiveDismissDisabled()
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
        switch model.loadState {
        case .loading:
            DSLoadingState()
        case .offline:
            // 연결이 없으면 다시 해 보기 대신 닫기. 연결되면 다시 연다(REV-01).
            DSEmptyState(title: model.loadMessage ?? "", systemImage: "wifi.slash") {
                Button(String(localized: .reviewClose)) { model.close() }
                    .dsSecondary()
            }
        case .failed:
            LoadFailedState(title: model.loadMessage ?? "") { Task { await model.retry() } }
        case .loaded:
            loaded
        }
    }

    private var loaded: some View {
        VStack(spacing: 0) {
            stepIndicator
            banners
            ScrollView {
                if let empty = model.emptyState {
                    // 넘겨 볼 사진이 없으면 이유와 할 일을 알린다(QA4-03).
                    DSEmptyState(title: empty.title, detail: empty.detail, systemImage: "icloud.and.arrow.up")
                        .padding(.top, DSSpacing.s8)
                } else if let photo = model.current {
                    VStack(alignment: .leading, spacing: DSSpacing.s4) {
                        photoCard(photo)
                        sentences(photo)
                    }
                    .padding(DSSpacing.s4)
                }
            }
            .gesture(
                DragGesture(minimumDistance: 40).onEnded { value in
                    if value.translation.width > 80 { Task { await model.previous() } }
                }
            )
            .accessibilityAction(named: Text(.reviewPreviousPhoto)) { Task { await model.previous() } }
            // 이전·다음(마치기)은 아래 버튼 자리(`DSBottomBar`)에 둔다. 버튼 글이 바뀌면 같이 움직인다.
            .dsBottomBar(animating: model.nextButtonText) { bottom }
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

    @ViewBuilder
    private var banners: some View {
        if let upload = model.uploadBannerText {
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                Text(upload).dsTextStyle(.body).fontWeight(.semibold)
                Text(.reviewUploadBannerDetail)
                    .dsTextStyle(.note)
                    .foregroundStyle(DSColor.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DSSpacing.s3)
            .background(DSColor.warningTint)
        }
        if let progress = model.digestProgress {
            ProgressBanner(done: progress.done, total: progress.total, title: String(localized: .reviewDigestTitle)) {
                total, shown in String(localized: .reviewDigestProgress(total, shown))
            }
            .padding(.horizontal, DSSpacing.s4)
            .padding(.top, DSSpacing.s2)
        }
    }

    /// 되짚어 보기 사진 카드의 썸네일. 원본 비율(약 3:4)에 맞춘 크기.
    private static let thumbnailSize = CGSize(width: 64, height: 84)

    private func photoCard(_ photo: ReviewPhoto) -> some View {
        // 탭하면 바로 원본. 쪽수는 원본 아래에서 사진을 보며 고친다(QA7-06).
        PhotoCell(
            pageText: model.pageText(photoId: photo.photoId),
            orderText: String(localized: .reviewPhotoOrder(photo.shotOrder)),
            hint: String(localized: .reviewOpenOriginalHint),
            thumbnailSize: Self.thumbnailSize,
            onTap: {
                Task {
                    if let data = await model.originalImage(photoId: photo.photoId), let image = UIImage(data: data) {
                        original = OriginalImage(photoId: photo.photoId, image: image)
                    }
                }
            },
            thumbnail: { ReviewThumbnail(model: model, photoId: photo.photoId) }
        )
    }

    @ViewBuilder
    private func sentences(_ photo: ReviewPhoto) -> some View {
        if model.isReplacing(photoId: photo.photoId) {
            // 다시 찍은 사진이 등록될 때까지(REV-08).
            Text(.reviewEmptyUploadingTitle)
                .dsTextStyle(.body)
                .foregroundStyle(DSColor.inkSecondary)
        } else {
            photoSentences(photo)
        }
    }

    @ViewBuilder
    private func photoSentences(_ photo: ReviewPhoto) -> some View {
        switch photo.status {
        case .queued, .processing, .registered, .unknown:
            VStack(alignment: .leading, spacing: DSSpacing.s2) {
                Text(.reviewDigesting).dsTextStyle(.body).foregroundStyle(DSColor.inkSecondary)
                ForEach(0..<3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: DSRadius.sm)
                        .fill(DSColor.surfaceSunken)
                        .frame(height: DSSpacing.tapMin)
                }
            }
        case .lowOcr, .failed:
            VStack(alignment: .leading, spacing: DSSpacing.s3) {
                WarningCard(
                    kind: .unreadable,
                    copy: WarningCard.Copy(
                        title: String(localized: .reviewUnreadableTitle),
                        message: String(localized: .reviewUnreadableMessage),
                        primaryTitle: String(localized: .reviewRetake),
                        secondaryTitles: [
                            .typeManually: String(localized: .reviewManualInput), .skip: String(localized: .reviewSkip),
                        ]),
                    disabledSecondaries: model.canAddManualText ? [] : [.typeManually],
                    onPrimary: { model.retake() },
                    onSecondary: { secondary in
                        switch secondary {
                        case .typeManually: startManualInput()
                        case .skip: Task { await model.skip() }
                        case .useAsIs: break
                        }
                    }
                )
                manualRows(photo)
            }
        case .ready:
            VStack(alignment: .leading, spacing: DSSpacing.s3) {
                if model.isShowingOtherSentences {
                    otherSentenceList
                } else {
                    Text(
                        model.showsKeySentences
                            ? String(localized: .reviewKeySentencesTitle)
                            : String(localized: .reviewMarkedSentencesTitle)
                    ).dsTextStyle(.itemTitle)
                    let rows = model.rows
                    if rows.isEmpty {
                        // 표시도 추천도 없는 페이지. 제목 아래가 비지 않게 갈 길을 알린다(QA7-04).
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
                                    rightSelected: row.isSelected, spacing: DSSpacing.s3)
                            }
                            rowView(row)
                        }
                        .transition(Self.rowTransition)
                    }
                    if photo.otherSentenceCount > 0 {
                        Button(String(localized: .reviewOtherSentences(photo.otherSentenceCount))) {
                            Task { await model.showOtherSentences() }
                        }
                        .dsTextStyle(.body)
                        .dsText()
                    }
                }
                manualRows(photo)
                manualInputButton
            }
            // 체크, 묶기, 나누기, 펼치기를 같은 곡선 하나로 옮긴다. 함께 바뀌어도 곡선이 같아 한 번만 움직인다.
            .dsAnimation(value: model.rows)
            .dsAnimation(value: model.pageRows)
            .dsAnimation(value: model.isShowingOtherSentences)
            .sensoryFeedback(.selection, trigger: model.selection(photoId: photo.photoId)?.ranges)
            // 나갔다 다시 들어오면 고른 다른 문장의 글이 없다. 문장을 받아 채운다.
            .task(id: "\(photo.photoId)-\(model.needsSentenceTexts)") {
                if model.needsSentenceTexts { await model.loadSentences() }
            }
        }
    }

    private func editManualText(at index: Int, _ text: String) {
        manualText = text
        manualEdit = ManualEdit(index: index)
    }

    private func startManualInput() {
        manualText = ""
        manualEdit = ManualEdit(index: nil)
    }

    private var manualInputButton: some View {
        Button(String(localized: .reviewManualInput)) { startManualInput() }
            .dsTextStyle(.body)
            .dsText()
            .disabled(!model.canAddManualText)
    }

    @ViewBuilder
    private func manualRows(_ photo: ReviewPhoto) -> some View {
        let texts = model.selection(photoId: photo.photoId)?.manualTexts ?? []
        ForEach(Array(texts.enumerated()), id: \.offset) { offset, text in
            // 직접 쓴 문장은 체크를 끌 수 없다. 탭하면 고치기와 지우기 메뉴(QA7-05).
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
        }
    }

    /// 접힌 목록 줄. 묶음이면 문장마다 줄을 바꾸고 문장 사이에 가위를 둔다(QA6-02).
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
            })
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

    /// 다른 문장(S09, `v2-ReviewMore`). 고른 이웃 문장은 접힌 목록처럼 한 줄로 묶는다(QA6-01).
    private var otherSentenceList: some View {
        let rows = model.pageRows
        return VStack(alignment: .leading, spacing: DSSpacing.s2) {
            HStack {
                Text(.reviewPageSentencesTitle).dsTextStyle(.itemTitle)
                Spacer()
                Button(String(localized: .reviewCollapse)) { model.hideOtherSentences() }
                    .dsTextStyle(.body)
                    .dsText()
            }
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
            if let hint = model.completeHint, model.index >= model.photos.count - 1 {
                DSBottomBarNote(hint)
            }
            if model.showsCloseWithoutSaving {
                Button(String(localized: .reviewCloseWithoutSaving)) { model.closeWithoutSaving() }
                    .dsSecondary()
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
                        || (model.index >= model.photos.count - 1 && !model.canComplete))
            }
        }
    }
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

/// 원본 보기(REV-07). 확대 보기(`ZoomableImage`, QA2-17). 아래 바에서 쪽수를 고친다(QA7-06).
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
                .dsBottomBar { pageBar }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { dismiss() }
                            .accessibilityLabel(String(localized: .reviewClose))
                    }
                }
        }
        // 키운 채 끌면 사진을 옮긴다. 시트가 닫히지 않게 한다(QA2-17).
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
                .background(.fill.tertiary, in: .rect(cornerRadius: DSRadius.sm))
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
