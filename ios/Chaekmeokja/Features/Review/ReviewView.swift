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

    init(model: ReviewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("되짚어 보기")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("닫기") { model.close() }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Text(model.positionText)
                            .font(.subheadline)
                            .foregroundStyle(DSColor.inkSecondary)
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
                if let photo = model.current {
                    VStack(alignment: .leading, spacing: DSSpacing.s4) {
                        photoCard(photo)
                        sentences(photo)
                    }
                    .padding(DSSpacing.s4)
                }
            }
            .gesture(
                DragGesture(minimumDistance: 40).onEnded { value in
                    if value.translation.width > 80 { model.showPrevious() }
                }
            )
            bottom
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
            VStack(alignment: .leading, spacing: DSSpacing.s2) {
                Label("글자를 잘 읽지 못했어요", systemImage: "exclamationmark.triangle")
                    .font(.subheadline.weight(.semibold))
            }
            .padding(DSSpacing.s3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DSColor.warningTint, in: RoundedRectangle(cornerRadius: DSRadius.md))
        case .ready:
            let selected = Set(model.selection(photoId: photo.photoId)?.ranges ?? [])
            VStack(alignment: .leading, spacing: DSSpacing.s3) {
                if model.showsKeySentences {
                    Text("이 페이지의 핵심 문장").font(.headline)
                    ForEach(photo.recommended, id: \.start) { item in
                        sentenceRow(item.text, range: ReviewRange(start: item.start, end: item.end), selected: selected)
                            .font(.title3)
                    }
                } else {
                    Text("표시한 문장").font(.headline)
                    ForEach(photo.marked, id: \.start) { item in
                        sentenceRow(item.text, range: ReviewRange(start: item.start, end: item.end), selected: selected)
                    }
                    if !photo.recommended.isEmpty {
                        Text("추천 문장").font(.headline)
                        ForEach(photo.recommended, id: \.start) { item in
                            sentenceRow(
                                item.text, range: ReviewRange(start: item.start, end: item.end), selected: selected)
                        }
                    }
                }
                if photo.otherSentenceCount > 0 {
                    Text("이 페이지의 다른 문장 보기 \(photo.otherSentenceCount)")
                        .font(.subheadline)
                        .foregroundStyle(DSColor.inkSecondary)
                }
            }
        }
    }

    private func sentenceRow(_ text: String, range: ReviewRange, selected: Set<ReviewRange>) -> some View {
        HStack(alignment: .top, spacing: DSSpacing.s3) {
            Image(systemName: selected.contains(range) ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(selected.contains(range) ? DSColor.brand : DSColor.inkTertiary)
            // 문장은 끝까지 보인다(REV-11).
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(DSSpacing.s3)
        .background(DSColor.surface, in: RoundedRectangle(cornerRadius: DSRadius.md))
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
            Button(model.nextButtonText) { model.showNext() }
                .dsPrimary()
                .disabled(model.index >= model.photos.count - 1 && !model.canComplete)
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
        .task(id: photoId) {
            // 원본을 그대로 풀지 않고 작게 줄여 푼다(메모리).
            if let url = await model.localImageURL(photoId: photoId) {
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
                        Button("닫기") { dismiss() }
                    }
                }
        }
    }
}
