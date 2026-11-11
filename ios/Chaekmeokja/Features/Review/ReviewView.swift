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

    init(model: ReviewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            content
                .animation(.smooth, value: model.loadState)
                .navigationTitle("되짚어 보기")
                .navigationSubtitle(model.positionText)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { Task { await model.closeReview() } }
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
                    Button("다시 해 보기") { Task { await model.retry() } }
                        .dsPrimary()
                } else {
                    Button("닫기") { model.close() }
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
            .accessibilityAction(named: "이전 사진") { Task { await model.previous() } }
            if let notice = model.mergeNotice {
                mergeBanner(notice)
            }
            bottom
        }
        .animation(.smooth, value: model.mergeNotice)
    }

    /// "옆 문장과 묶었어요" 띠. 3초 뒤 사라진다.
    private func mergeBanner(_ notice: MergeNotice) -> some View {
        HStack {
            Text("옆 문장과 묶었어요").font(.subheadline)
            Spacer()
            Button("따로 두기") { model.keepApart() }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(TextButtonStyle())
        }
        .padding(.horizontal, DSSpacing.s4)
        .padding(.vertical, DSSpacing.s2)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, DSSpacing.s4)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .task(id: notice) {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            model.dismissMergeNotice()
        }
    }

    @ViewBuilder
    private var banners: some View {
        if let upload = model.uploadBannerText {
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                Text(upload).font(.subheadline.weight(.semibold))
                Text("연결되면 찍은 순서 자리에 들어가요")
                    .font(.footnote)
                    .foregroundStyle(DSColor.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DSSpacing.s3)
            .background(DSColor.warningTint)
        }
        if let progress = model.progressText {
            HStack {
                Text("소화 중").font(.subheadline.weight(.semibold))
                Spacer()
                Text(progress).font(.footnote).foregroundStyle(DSColor.inkSecondary)
            }
            .padding(DSSpacing.s3)
            .background(DSColor.brandTint)
        }
    }

    private func photoCard(_ photo: ReviewPhoto) -> some View {
        // 탭하면 바로 원본. 쪽수는 원본 아래에서 사진을 보며 고친다(QA7-06).
        Button {
            Task {
                if let data = await model.originalImage(photoId: photo.photoId), let image = UIImage(data: data) {
                    original = OriginalImage(photoId: photo.photoId, image: image)
                }
            }
        } label: {
            HStack(spacing: DSSpacing.s3) {
                ReviewThumbnail(model: model, photoId: photo.photoId)
                    .frame(width: 64, height: 84)
                    .clipShape(RoundedRectangle(cornerRadius: DSRadius.sm))
                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                    Text(model.pageText(photoId: photo.photoId)).font(.headline)
                    Text("\(photo.shotOrder)번째 사진").font(.subheadline)
                    Text("탭해서 원본 보기")
                        .font(.footnote)
                        .foregroundStyle(DSColor.inkSecondary)
                }
                Spacer()
            }
            .padding(DSSpacing.s3)
            .background(DSColor.surface, in: RoundedRectangle(cornerRadius: DSRadius.md))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func sentences(_ photo: ReviewPhoto) -> some View {
        if model.isReplacing(photoId: photo.photoId) {
            // 다시 찍은 사진이 등록될 때까지(REV-08).
            Text("올리는 중")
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
                Text("소화 중이에요").font(.subheadline).foregroundStyle(DSColor.inkSecondary)
                ForEach(0..<3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: DSRadius.sm)
                        .fill(DSColor.surfaceSunken)
                        .frame(height: 44)
                }
            }
        case .lowOcr, .failed:
            VStack(alignment: .leading, spacing: DSSpacing.s3) {
                VStack(alignment: .leading, spacing: DSSpacing.s2) {
                    Label("글자를 잘 읽지 못했어요", systemImage: "exclamationmark.triangle")
                        .font(.subheadline.weight(.semibold))
                    Button("다시 찍기") { model.retake() }
                        .dsPrimary()
                    manualInputButton
                    Button("건너뛰기") { Task { await model.skip() } }
                        .font(.subheadline)
                        .buttonStyle(TextButtonStyle())
                }
                .padding(DSSpacing.s3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DSColor.warningTint, in: RoundedRectangle(cornerRadius: DSRadius.md))
                manualRows(photo)
            }
        case .ready:
            VStack(alignment: .leading, spacing: DSSpacing.s3) {
                if model.isShowingOtherSentences {
                    otherSentenceList
                } else {
                    Text(model.showsKeySentences ? "이 페이지의 핵심 문장" : "표시한 문장").font(.headline)
                    let rows = model.rows
                    if rows.isEmpty {
                        // 표시도 추천도 없는 페이지. 제목 아래가 비지 않게 갈 길을 알린다(QA7-04).
                        Text(
                            photo.otherSentenceCount > 0
                                ? "고를 만한 문장을 찾지 못했어요. 이 페이지 문장에서 골라 주세요"
                                : "이 페이지에서 문장을 찾지 못했어요. 직접 입력해 주세요"
                        )
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    }
                    ForEach(Array(rows.enumerated()), id: \.element.id) { offset, row in
                        if offset > 0, rows[offset - 1].isSelected, row.isSelected,
                            rows[offset - 1].range.end + 1 == row.range.start
                        {
                            joinButton(rows[offset - 1].range, row.range)
                        }
                        rowView(row)
                    }
                    if photo.otherSentenceCount > 0 {
                        Button("이 페이지의 다른 문장 보기 \(photo.otherSentenceCount)") {
                            Task { await model.showOtherSentences() }
                        }
                        .font(.subheadline)
                        .buttonStyle(TextButtonStyle())
                    }
                }
                manualRows(photo)
                manualInputButton
            }
            // 체크, 묶기, 나누기, 펼치기를 같은 곡선으로 옮긴다. 줄이 생기고 없어질 때는 옅어지며 바뀐다.
            .animation(.smooth, value: model.rows)
            .animation(.smooth, value: model.pageRows)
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

    private var manualInputButton: some View {
        Button("직접 입력하기") {
            manualText = ""
            manualEdit = ManualEdit(index: nil)
        }
        .font(.subheadline)
        .buttonStyle(TextButtonStyle())
        .disabled(!model.canAddManualText)
    }

    @ViewBuilder
    private func manualRows(_ photo: ReviewPhoto) -> some View {
        let texts = model.selection(photoId: photo.photoId)?.manualTexts ?? []
        ForEach(Array(texts.enumerated()), id: \.offset) { offset, text in
            // 직접 쓴 문장은 체크를 끌 수 없다. 탭하면 고치기와 지우기 메뉴(QA7-05).
            // 옆으로 밀기는 이전 사진 넘기기와 겹쳐 쓰지 않는다.
            Menu {
                Button("고치기", systemImage: "pencil") { editManualText(at: offset, text) }
                Button("지우기", systemImage: "trash", role: .destructive) { removingManualIndex = offset }
            } label: {
                rowLabel(text, isSelected: true, tag: "직접 입력")
            }
            .buttonStyle(.plain)
            // 묻는 창은 그 줄에 붙인다. 화면 전체에 붙이면 팝오버가 화면 위쪽에서 뜬다.
            .confirmationDialog(
                "직접 쓴 문장을 지울까요?",
                isPresented: Binding(
                    get: { removingManualIndex == offset }, set: { if !$0 { removingManualIndex = nil } }),
                titleVisibility: .visible
            ) {
                Button("지우기", role: .destructive) {
                    model.removeManualText(at: offset)
                    removingManualIndex = nil
                }
                Button("그대로 두기", role: .cancel) { removingManualIndex = nil }
            }
            .accessibilityAddTraits(.isSelected)
            .accessibilityHint("탭하면 고치기와 지우기를 골라요")
            .accessibilityAction(named: "지우기") { removingManualIndex = offset }
        }
    }

    /// 접힌 목록 줄. 묶음이면 문장마다 줄을 바꾸고 문장 사이에 가위를 둔다(QA6-02).
    @ViewBuilder
    private func rowView(_ row: ReviewRow) -> some View {
        let parts = model.sentences(in: row.range)
        if row.range.end > row.range.start, parts.count == row.range.end - row.range.start + 1 {
            bundleRow(
                range: row.range, texts: parts.map(\.text), boundaries: parts.dropLast().map(\.idx),
                isSelected: row.isSelected, tag: row.kind == .recommended ? "추천" : nil,
                style: model.showsKeySentences ? .sentence : .body
            ) { model.toggle(row.range) }
        } else {
            Button {
                model.toggle(row.range)
            } label: {
                rowLabel(
                    row.text, isSelected: row.isSelected, tag: row.kind == .recommended ? "추천" : nil,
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
            Text(tag.map { "\($0), \(texts.count)문장 묶음" } ?? "\(texts.count)문장 묶음")
                .font(.caption.weight(.semibold))
                .foregroundStyle(DSColor.brand)
                .padding(.leading, 30)
            ForEach(Array(texts.enumerated()), id: \.offset) { offset, text in
                Button(action: onToggle) {
                    HStack(alignment: .top, spacing: DSSpacing.s3) {
                        if offset == 0 {
                            checkMark(isSelected)
                        } else {
                            Color.clear.frame(width: 22, height: 1)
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
                    if isSelected {
                        Button {
                            model.cut(range, after: boundaries[offset])
                        } label: {
                            // 점선 가운데 "나누기" 캡슐. 점선 줄 어디를 눌러도 나뉜다(44pt).
                            HStack(spacing: DSSpacing.s2) {
                                dashed
                                Text("나누기")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(DSColor.brand)
                                    .padding(.horizontal, DSSpacing.s3)
                                    .padding(.vertical, DSSpacing.s1)
                                    .background(DSColor.surface, in: Capsule())
                                    .overlay(Capsule().stroke(DSColor.brand, lineWidth: 1))
                                dashed
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    } else {
                        Color.clear.frame(height: DSSpacing.s1)
                    }
                }
            }
        }
        .padding(DSSpacing.s3)
        .background(isSelected ? DSColor.brandTint : DSColor.surface, in: RoundedRectangle(cornerRadius: DSRadius.md))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(texts.count)문장 묶음. " + texts.joined(separator: " "))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { onToggle() }
        .accessibilityActions {
            if isSelected {
                ForEach(Array(boundaries.enumerated()), id: \.offset) { offset, idx in
                    Button("\(offset + 1)번째 문장 뒤에서 나누기") { model.cut(range, after: idx) }
                }
            }
        }
    }

    private var dashed: some View {
        DashedLine()
            .stroke(DSColor.brand.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            .frame(height: 1)
    }

    private func checkMark(_ isSelected: Bool) -> some View {
        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            // 해보기 목록과 같은 체크 바뀜(SF Symbols 효과).
            .contentTransition(.symbolEffect(.replace))
            .foregroundStyle(isSelected ? DSColor.brand : DSColor.inkTertiary)
            .frame(width: 22)
            .accessibilityHidden(true)
    }

    /// 나눈 틈: 바로 붙은 두 선택 줄을 다시 잇는다.
    private func joinButton(_ left: ReviewRange, _ right: ReviewRange) -> some View {
        Button {
            model.join(left, right)
        } label: {
            Label("다시 잇기", systemImage: "link")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(DSColor.brand)
                .padding(.horizontal, DSSpacing.s3)
                .padding(.vertical, DSSpacing.s1)
                .overlay(Capsule().stroke(DSColor.brand, lineWidth: 1))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }

    private func rowLabel(_ text: String, isSelected: Bool, tag: String?, style: SentenceStyle = .body) -> some View {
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
                    Text("문장을 불러오고 있어요").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Text(text)
                        .sentenceStyle(style)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(DSSpacing.s3)
        .background(isSelected ? DSColor.brandTint : DSColor.surface, in: RoundedRectangle(cornerRadius: DSRadius.md))
    }

    /// 다른 문장(S09, `v2-ReviewMore`). 고른 이웃 문장은 접힌 목록처럼 한 줄로 묶는다(QA6-01).
    private var otherSentenceList: some View {
        let rows = model.pageRows
        return VStack(alignment: .leading, spacing: DSSpacing.s2) {
            HStack {
                Text("이 페이지의 문장").font(.headline)
                Spacer()
                Button("접기") { model.hideOtherSentences() }
                    .font(.subheadline)
                    .buttonStyle(TextButtonStyle())
            }
            ForEach(Array(rows.enumerated()), id: \.element.id) { offset, row in
                if offset > 0, rows[offset - 1].isSelected, row.isSelected,
                    rows[offset - 1].range.end + 1 == row.range.start
                {
                    joinButton(rows[offset - 1].range, row.range)
                }
                if row.sentences.count > 1 {
                    bundleRow(
                        range: row.range, texts: row.sentences.map(\.text),
                        boundaries: row.sentences.dropLast().map(\.idx), isSelected: row.isSelected, tag: row.tag,
                        style: .body
                    ) { model.tapSentence(idx: row.range.start) }
                } else {
                    Button {
                        model.tapSentence(idx: row.range.start)
                    } label: {
                        rowLabel(row.sentences.first?.text ?? "", isSelected: row.isSelected, tag: row.tag)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(row.isSelected ? .isSelected : [])
                }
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
                Button("저장하지 않고 닫기") { model.closeWithoutSaving() }
                    .dsSecondary()
            }
            HStack(spacing: DSSpacing.s2) {
                // 밀어 넘기기만으로는 앞 사진을 찾기 어렵다. 보이는 버튼도 둔다.
                if model.index > 0 {
                    Button("이전") { Task { await model.previous() } }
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

/// 원본 보기(REV-07). 두 손가락으로 확대한다. 아래 바에서 쪽수를 고친다(QA7-06).
private struct ReviewOriginalViewer: View {
    let model: ReviewModel
    let photoId: String
    let image: UIImage
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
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
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .scaleEffect(scale)
                .gesture(
                    MagnifyGesture()
                        .onChanged { value in scale = max(1, lastScale * value.magnification) }
                        .onEnded { _ in lastScale = scale }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.black)
                .onTapGesture { isEditingPage = false }
                .safeAreaInset(edge: .bottom) { pageBar }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { dismiss() }
                    }
                }
        }
        .onAppear { pageText = savedPageText }
    }

    private var pageBar: some View {
        HStack(spacing: DSSpacing.s3) {
            Text("쪽수").font(.subheadline)
            TextField("없음", text: $pageText)
                .keyboardType(.numberPad)
                .focused($isEditingPage)
                .multilineTextAlignment(.center)
                .frame(width: 88, height: 36)
                .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: DSRadius.sm))
                .accessibilityLabel("쪽수")
            Spacer()
            Button("저장") {
                let text = pageText
                isSaving = true
                Task {
                    await model.changePageNumber(photoId: photoId, text: text)
                    isSaving = false
                    if savedPageText == text.trimmingCharacters(in: .whitespaces) { isEditingPage = false }
                }
            }
            .buttonStyle(.glassProminent)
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
                    .background(DSColor.surface, in: RoundedRectangle(cornerRadius: DSRadius.md))
            }
            .padding(DSSpacing.s4)
            .navigationTitle(editingIndex == nil ? "직접 입력" : "직접 쓴 문장 고치기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") {
                        if isDirty { isConfirmingDiscard = true } else { onDone() }
                    }
                    .confirmationDialog("고친 글을 버릴까요?", isPresented: $isConfirmingDiscard) {
                        Button("변경 사항 버리기", role: .destructive, action: onDone)
                        Button("계속 고치기", role: .cancel) {}
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장", role: .confirm) {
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
                        Button("이 문장 지우기", role: .destructive) { isConfirmingDelete = true }
                            .tint(.red)
                            .confirmationDialog(
                                "직접 쓴 문장을 지울까요?", isPresented: $isConfirmingDelete, titleVisibility: .visible
                            ) {
                                Button("지우기", role: .destructive) {
                                    model.removeManualText(at: editingIndex)
                                    onDone()
                                }
                                Button("그대로 두기", role: .cancel) {}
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

/// 글자만 있는 작은 버튼. 보이는 크기는 그대로 두고 누르는 높이만 44pt로 넓힌다.
private struct TextButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(DSColor.inkTertiary))
            .opacity(configuration.isPressed ? 0.5 : 1)
            .frame(minHeight: DSSpacing.tapMin)
            .contentShape(.rect)
    }
}

/// 떠 있는 다시 찍기 화면 하나.
private struct RetakePresentation: Identifiable {
    let model: CaptureModel
    var id: ObjectIdentifier { ObjectIdentifier(model) }
}
