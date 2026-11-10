import APIClient
import DesignSystem
import ImageIO
import SwiftUI

/// 되짚어 보기(S08, `v2-Review*`).
struct ReviewView: View {
    @State private var model: ReviewModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var editingPage: ReviewPhoto?
    @State private var pageText = ""
    @State private var original: OriginalImage?
    @State private var isEnteringManual = false
    @State private var manualText = ""
    @State private var splitting: ReviewRange?
    @State private var splitPoints: Set<Int> = []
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
        .alert("쪽수 고치기", isPresented: Binding(get: { editingPage != nil }, set: { if !$0 { editingPage = nil } })) {
            TextField("쪽수", text: $pageText)
                .keyboardType(.numberPad)
            Button("저장") {
                if let photo = editingPage {
                    let text = pageText
                    Task { await model.changePageNumber(photoId: photo.photoId, text: text) }
                }
                editingPage = nil
            }
            .disabled(!ReviewModel.isValidPageNumber(pageText))
            Button("취소", role: .cancel) { editingPage = nil }
        }
        .sheet(isPresented: $isEnteringManual) {
            ManualInputSheet(model: model, text: $manualText) { isEnteringManual = false }
        }
        .sheet(item: Binding(get: { splitting.map(SplitTarget.init) }, set: { if $0 == nil { splitting = nil } })) {
            target in
            SplitSheet(
                sentences: model.sentences(in: target.range), points: $splitPoints,
                onCancel: { splitting = nil },
                onDone: {
                    model.split(target.range, after: Array(splitPoints))
                    splitting = nil
                })
        }
        .fullScreenCover(
            item: Binding(get: { model.capture.map(RetakePresentation.init) }, set: { _ in })
        ) { presentation in
            CaptureView(model: presentation.model)
        }
        .sheet(item: $original) { item in
            ReviewOriginalViewer(image: item.image)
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
            bottom
        }
        .confirmationDialog(
            "직접 쓴 문장을 지울까요?",
            isPresented: Binding(
                get: { removingManualIndex != nil }, set: { if !$0 { removingManualIndex = nil } }),
            titleVisibility: .visible
        ) {
            Button("지우기", role: .destructive) {
                if let index = removingManualIndex { model.removeManualText(at: index) }
                removingManualIndex = nil
            }
            Button("그대로 두기", role: .cancel) { removingManualIndex = nil }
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
        Menu {
            Button("원본 보기") {
                Task {
                    if let data = await model.originalImage(photoId: photo.photoId), let image = UIImage(data: data) {
                        original = OriginalImage(image: image)
                    }
                }
            }
            Button("쪽수 고치기") {
                pageText = photo.pageNumber.map(String.init) ?? ""
                editingPage = photo
            }
        } label: {
            HStack(spacing: DSSpacing.s3) {
                ReviewThumbnail(model: model, photoId: photo.photoId)
                    .frame(width: 64, height: 84)
                    .clipShape(RoundedRectangle(cornerRadius: DSRadius.sm))
                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                    Text(model.pageText(photoId: photo.photoId)).font(.headline)
                    Text("\(photo.shotOrder)번째 사진").font(.subheadline)
                    Text("탭해서 원본 보기, 쪽수 고치기")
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
                    ForEach(model.rows) { row in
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
        }
    }

    private var manualInputButton: some View {
        Button("직접 입력하기") {
            manualText = ""
            isEnteringManual = true
        }
        .font(.subheadline)
        .buttonStyle(TextButtonStyle())
        .disabled(!model.canAddManualText)
    }

    @ViewBuilder
    private func manualRows(_ photo: ReviewPhoto) -> some View {
        let texts = model.selection(photoId: photo.photoId)?.manualTexts ?? []
        ForEach(Array(texts.enumerated()), id: \.offset) { offset, text in
            // 직접 쓴 문장은 고르기를 끌 수 없어 탭하면 지운다. 쓴 글을 잃으니 먼저 묻는다.
            Button {
                removingManualIndex = offset
            } label: {
                rowLabel(text, isSelected: true, tag: "직접 입력")
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isSelected)
            .accessibilityHint("탭하면 지울지 물어요")
        }
    }

    @ViewBuilder
    private func rowView(_ row: ReviewRow) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.s1) {
            Button {
                model.toggle(row.range)
            } label: {
                rowLabel(
                    row.text, isSelected: row.isSelected, tag: row.kind == .recommended ? "추천" : nil,
                    style: model.showsKeySentences ? .sentence : .body)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(row.isSelected ? .isSelected : [])
            if row.isSelected, row.range.end > row.range.start {
                Button(row.range.end - row.range.start == 1 ? "나누기" : "여기서 나누기") {
                    Task {
                        // 문장을 받아야 나뉜 줄에 글이 보인다.
                        guard await model.loadSentences() else { return }
                        if row.range.end - row.range.start == 1 {
                            model.split(row.range, after: [row.range.start])
                        } else {
                            splitting = row.range
                            splitPoints = []
                        }
                    }
                }
                .font(.footnote)
                .buttonStyle(TextButtonStyle())
            }
        }
        if let photoId = model.current?.photoId,
            let original = model.splitOriginals(photoId: photoId).first(where: {
                $0.start == row.range.start
            })
        {
            HStack {
                Text("나눴어요").font(.footnote).foregroundStyle(DSColor.inkSecondary)
                Button("다시 합치기") { model.merge(original) }
                    .font(.footnote)
                    .buttonStyle(TextButtonStyle())
            }
        }
    }

    private func rowLabel(_ text: String, isSelected: Bool, tag: String?, style: SentenceStyle = .body) -> some View {
        HStack(alignment: .top, spacing: DSSpacing.s3) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isSelected ? DSColor.brand : DSColor.inkTertiary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                if let tag {
                    Text(tag).font(.caption).foregroundStyle(DSColor.inkSecondary)
                }
                // 문장은 끝까지 보인다(REV-11).
                // 문장 본문은 본명조(QA4-04).
                Text(text)
                    .sentenceStyle(style)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(DSSpacing.s3)
        .background(DSColor.surface, in: RoundedRectangle(cornerRadius: DSRadius.md))
    }

    /// 다른 문장(S09, `v2-ReviewMore`).
    private var otherSentenceList: some View {
        let selected = model.current.flatMap { model.selection(photoId: $0.photoId) }?.ranges ?? []
        return VStack(alignment: .leading, spacing: DSSpacing.s2) {
            HStack {
                Text("이 페이지의 문장").font(.headline)
                Spacer()
                Button("접기") { model.hideOtherSentences() }
                    .font(.subheadline)
                    .buttonStyle(TextButtonStyle())
            }
            ForEach(model.otherSentences, id: \.idx) { sentence in
                let isSelected = selected.contains { $0.start <= sentence.idx && sentence.idx <= $0.end }
                Button {
                    model.tapSentence(idx: sentence.idx)
                } label: {
                    rowLabel(
                        sentence.text, isSelected: isSelected,
                        tag: sentence.marked ? "표시한 문장" : (sentence.recommended ? "추천" : nil))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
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
                    Text(model.nextButtonText).frame(maxWidth: .infinity)
                }
                .dsPrimary()
                .disabled(
                    model.isSaving || model.isCompleting
                        || (model.index >= model.photos.count - 1 && !model.canComplete))
            }
        }
        .padding(DSSpacing.s4)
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
    let image: UIImage
}

/// 원본 보기(REV-07). 두 손가락으로 확대한다.
private struct ReviewOriginalViewer: View {
    let image: UIImage
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1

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
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { dismiss() }
                    }
                }
        }
    }
}

private struct SplitTarget: Identifiable {
    let range: ReviewRange
    var id: String { "\(range.start)-\(range.end)" }
}

/// 3문장 이상 범위 나누기(REV-04). 문장 사이마다 "여기서 나누기".
private struct SplitSheet: View {
    let sentences: [ReviewSentence]
    @Binding var points: Set<Int>
    /// 나누기는 완료를 눌러야 들어가므로, 취소는 아무것도 바꾸지 않고 닫는다.
    let onCancel: () -> Void
    let onDone: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.s2) {
                    ForEach(Array(sentences.enumerated()), id: \.element.idx) { offset, sentence in
                        Text(sentence.text)
                            .sentenceStyle(.body)
                            .fixedSize(horizontal: false, vertical: true)
                        if offset < sentences.count - 1 {
                            Button(points.contains(sentence.idx) ? "여기서 나눠요" : "여기서 나누기") {
                                if points.contains(sentence.idx) {
                                    points.remove(sentence.idx)
                                } else {
                                    points.insert(sentence.idx)
                                }
                            }
                            .font(.footnote)
                            .buttonStyle(TextButtonStyle())
                        }
                    }
                }
                .padding(DSSpacing.s4)
            }
            .navigationTitle("묶음 나누기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료", role: .confirm, action: onDone).disabled(points.isEmpty)
                }
            }
        }
    }
}

/// 직접 입력(REV-10, `v2-ManualInput`). 위는 원본, 아래는 여러 줄 입력.
private struct ManualInputSheet: View {
    let model: ReviewModel
    @Binding var text: String
    let onDone: () -> Void
    @State private var image: UIImage?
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
            .navigationTitle("직접 입력")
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
                        model.addManualText(text)
                        onDone()
                    }
                    .disabled(!model.canSaveManualText(text))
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
