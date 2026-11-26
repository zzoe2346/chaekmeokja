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
    /// 고르기·나누기·잇기 곡선. 너무 빠르면 급해 보이고, 길면 옛 줄이 남아 보인다.
    private static let rowMotion = Animation.smooth(duration: 0.4)
    /// 줄이 생기고 없어질 때. 없어지는 줄은 바로 지우고, 새 줄은 자리를 잡은 뒤 드러낸다.
    private static let rowTransition = AnyTransition.asymmetric(
        insertion: .opacity.animation(.easeOut(duration: 0.24).delay(0.12)),
        removal: .opacity.animation(.easeOut(duration: 0.08))
    )

    init(model: ReviewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            content
                .animation(.smooth, value: model.loadState)
                // 세션 화면 네 단계(S05, S08, S10, S11)가 같은 배경을 쓴다.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(DSColor.bg)
                .navigationTitle(String(localized: .reviewTitle))
                .navigationSubtitle(model.positionText)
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
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .offline, .failed:
            VStack(spacing: DSSpacing.s4) {
                Text(model.loadMessage ?? "")
                    .font(.headline)
                if model.loadState == .failed {
                    Button(String(localized: .reviewRetry)) { Task { await model.retry() } }
                        .dsPrimary()
                } else {
                    Button(String(localized: .reviewClose)) { model.close() }
                        .dsSecondary()
                }
            }
            .padding(DSSpacing.s4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .loaded:
            loaded
        }
    }

    private var loaded: some View {
        VStack(spacing: 0) {
            banners
            ScrollView {
                if let empty = model.emptyState {
                    // 넘겨 볼 사진이 없으면 이유와 할 일을 알린다(QA4-03).
                    ContentUnavailableView {
                        Label(empty.title, systemImage: "icloud.and.arrow.up")
                    } description: {
                        Text(empty.detail)
                    }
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
            bottom
        }
    }

    @ViewBuilder
    private var banners: some View {
        if let upload = model.uploadBannerText {
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                Text(upload).font(.subheadline.weight(.semibold))
                Text(.reviewUploadBannerDetail)
                    .font(.footnote)
                    .foregroundStyle(DSColor.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DSSpacing.s3)
            .background(DSColor.warningTint)
        }
        if let progress = model.digestProgress {
            ProgressBanner(done: progress.done, total: progress.total)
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
            order: photo.shotOrder,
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
                .font(.subheadline)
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
                Text(.reviewDigesting).font(.subheadline).foregroundStyle(DSColor.inkSecondary)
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
                    ).font(.headline)
                    let rows = model.rows
                    if rows.isEmpty {
                        // 표시도 추천도 없는 페이지. 제목 아래가 비지 않게 갈 길을 알린다(QA7-04).
                        Text(
                            photo.otherSentenceCount > 0
                                ? String(localized: .reviewNoRowsPickOthers)
                                : String(localized: .reviewNoRowsTypeManually)
                        )
                        .font(.subheadline)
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
                        .font(.subheadline)
                        .dsText()
                    }
                }
                manualRows(photo)
                manualInputButton
            }
            // 체크, 묶기, 나누기, 펼치기를 같은 곡선으로 옮긴다. 줄이 생기고 없어질 때는 옅어지며 바뀐다.
            .animation(Self.rowMotion, value: model.rows)
            .animation(Self.rowMotion, value: model.pageRows)
            .animation(.smooth, value: model.isShowingOtherSentences)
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
            .font(.subheadline)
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
                rowLabel(text, isSelected: true, tag: String(localized: .reviewTagManual))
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
        if row.range.end > row.range.start, parts.count == row.range.end - row.range.start + 1 {
            bundleRow(
                range: row.range, texts: parts.map(\.text), boundaries: parts.dropLast().map(\.idx),
                isSelected: row.isSelected,
                tag: row.kind == .recommended ? String(localized: .reviewTagRecommended) : nil,
                style: model.showsKeySentences ? .sentence : .body
            ) { model.toggle(row.range) }
        } else {
            Button {
                model.toggle(row.range)
            } label: {
                rowLabel(
                    row.text, isSelected: row.isSelected,
                    tag: row.kind == .recommended ? String(localized: .reviewTagRecommended) : nil,
                    style: model.showsKeySentences ? .sentence : .body)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(row.isSelected ? .isSelected : [])
            // 묶음 문장을 받아야 문장마다 줄을 나눠 보일 수 있다.
            .task(id: row.range.end > row.range.start) {
                if row.range.end > row.range.start { await model.loadSentences() }
            }
        }
    }

    /// 묶음 한 줄: 체크 하나, 위에 "N문장 묶음", 문장 사이 가위(누르면 그 자리에서 나눔).
    private func bundleRow(
        range: ReviewRange, texts: [String], boundaries: [Int], isSelected: Bool, tag: String?,
        style: SentenceStyle, onToggle: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.s1) {
            Text(
                tag.map { String(localized: .reviewBundleTagged($0, texts.count)) }
                    ?? String(localized: .reviewBundle(texts.count))
            )
            .font(.caption.weight(.semibold))
            .foregroundStyle(DSColor.brand)
            .padding(.leading, Self.checkColumnWidth + DSSpacing.s3)
            ForEach(Array(texts.enumerated()), id: \.offset) { offset, text in
                Button(action: onToggle) {
                    HStack(alignment: .top, spacing: DSSpacing.s3) {
                        if offset == 0 {
                            checkMark(isSelected)
                        } else {
                            Color.clear.frame(width: Self.checkColumnWidth, height: 1)
                        }
                        Text(text)
                            .sentenceStyle(style)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if offset < boundaries.count {
                    // 고른 묶음은 점선 가운데 "나누기" 캡슐(44pt), 고르지 않은 묶음은 끊기지 않은 옅은 점선만 좁게 둔다.
                    // 고르기가 바뀌어도 뷰 구조는 그대로 두고 높이, 투명도, 크기만 바꾼다. 줄이 움직이는 동안
                    // 조각이 따로 나타나거나 옛 자리에 남지 않게. 고르지 않은 묶음에서는 묶음을 고른다.
                    Button {
                        switch ReviewCutTap.action(isSelected: isSelected) {
                        case .cut: model.cut(range, after: boundaries[offset])
                        case .toggle: onToggle()
                        }
                    } label: {
                        ZStack {
                            dashed
                                .opacity(isSelected ? 1 : 0.5)
                            Label(String(localized: .reviewSplit), systemImage: "scissors")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(DSColor.brand)
                                .padding(.horizontal, DSSpacing.s3)
                                .padding(.vertical, DSSpacing.s1)
                                .background(DSColor.surface, in: Capsule())
                                .overlay(Capsule().stroke(DSColor.brand, lineWidth: DSStroke.hairline))
                                .padding(.horizontal, DSSpacing.s2)
                                .background(isSelected ? DSColor.brandTint : DSColor.surface)
                                .opacity(isSelected ? 1 : 0)
                                .scaleEffect(isSelected ? 1 : 0.6)
                        }
                        .frame(height: isSelected ? 44 : DSSpacing.s2 * 2 + 1)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(DSSpacing.s3)
        .background(isSelected ? DSColor.brandTint : DSColor.surface, in: .rect(cornerRadius: DSRadius.md))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: .reviewBundleAccessibility(texts.count, texts.joined(separator: " "))))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { onToggle() }
        .accessibilityActions {
            if isSelected {
                ForEach(Array(boundaries.enumerated()), id: \.offset) { offset, idx in
                    Button(String(localized: .reviewCutAfter(offset + 1))) { model.cut(range, after: idx) }
                }
            }
        }
    }

    private var dashed: some View {
        DashedLine()
            .stroke(DSColor.brand.opacity(0.5), style: StrokeStyle(lineWidth: DSStroke.hairline, dash: [3, 3]))
            .frame(height: 1)
    }

    /// 체크 칸 폭. 묶음의 둘째 줄부터는 같은 폭을 비워 문장 첫 글자를 맞춘다.
    private static let checkColumnWidth: CGFloat = 22

    private func checkMark(_ isSelected: Bool) -> some View {
        DSCheckMark(isOn: isSelected, font: nil)
            .frame(width: Self.checkColumnWidth)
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
                .font(.footnote.weight(.semibold))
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

    private func rowLabel(
        _ text: String, isSelected: Bool, tag: String?, style: SentenceStyle = .body
    ) -> some View {
        HStack(alignment: .top, spacing: DSSpacing.s3) {
            checkMark(isSelected)
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                if let tag {
                    Text(tag).font(.caption).foregroundStyle(DSColor.inkSecondary)
                }
                // 문장은 끝까지 보인다(REV-11).
                // 문장 본문은 본명조(QA4-04).
                if text.isEmpty {
                    // 다시 들어와 문장을 받는 동안(QA7-01).
                    Text(.reviewLoadingSentence).font(.subheadline).foregroundStyle(DSColor.inkSecondary)
                } else {
                    Text(text)
                        .sentenceStyle(style)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(DSSpacing.s3)
        .background(isSelected ? DSColor.brandTint : DSColor.surface, in: .rect(cornerRadius: DSRadius.md))
    }

    /// 다른 문장(S09, `v2-ReviewMore`). 고른 이웃 문장은 접힌 목록처럼 한 줄로 묶는다(QA6-01).
    private var otherSentenceList: some View {
        let rows = model.pageRows
        return VStack(alignment: .leading, spacing: DSSpacing.s2) {
            HStack {
                Text(.reviewPageSentencesTitle).font(.headline)
                Spacer()
                Button(String(localized: .reviewCollapse)) { model.hideOtherSentences() }
                    .font(.subheadline)
                    .dsText()
            }
            ForEach(Array(rows.enumerated()), id: \.element.range.start) { offset, row in
                VStack(alignment: .leading, spacing: 0) {
                    if offset > 0 {
                        joinSlot(
                            rows[offset - 1].range, leftSelected: rows[offset - 1].isSelected, row.range,
                            rightSelected: row.isSelected, spacing: DSSpacing.s2)
                    }
                    if row.sentences.count > 1 {
                        bundleRow(
                            range: row.range, texts: row.sentences.map(\.text),
                            boundaries: row.sentences.dropLast().map(\.idx), isSelected: row.isSelected,
                            tag: row.tag,
                            style: .body
                        ) { model.tapSentence(idx: row.range.start) }
                    } else {
                        Button {
                            model.tapSentence(idx: row.range.start)
                        } label: {
                            rowLabel(
                                row.sentences.first?.text ?? "", isSelected: row.isSelected, tag: row.tag)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(row.isSelected ? .isSelected : [])
                    }
                }
                .transition(Self.rowTransition)
            }
        }
    }

    private var bottom: some View {
        VStack(spacing: DSSpacing.s2) {
            if let message = model.message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(DSColor.warning)
            }
            if let hint = model.completeHint, model.index >= model.photos.count - 1 {
                Text(hint)
                    .font(.footnote)
                    .foregroundStyle(DSColor.inkSecondary)
                    .multilineTextAlignment(.center)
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
        .padding(DSSpacing.s4)
        .animation(.smooth, value: model.nextButtonText)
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
                .safeAreaInset(edge: .bottom) { pageBar }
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

    private var pageBar: some View {
        VStack(spacing: DSSpacing.s2) {
            if let error = model.pageSaveError {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(DSColor.warning)
            }
            pageField
        }
    }

    private var pageField: some View {
        HStack(spacing: DSSpacing.s3) {
            Text(.reviewPageLabel).font(.subheadline)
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
        .padding(.horizontal, DSSpacing.s3)
        .padding(.bottom, DSSpacing.s2)
    }
}

/// 묶음 문장 사이 점선.
private struct DashedLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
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
