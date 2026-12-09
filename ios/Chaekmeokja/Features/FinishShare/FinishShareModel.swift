import DesignSystem
import Foundation
import Observation
import UIKit

/// 결산 공유 시트의 화면 모델. 시안과 소개할 문장을 고르고, "공유하기"를 누르면 그때 영상을 만들어 iOS 공유 시트에 넘긴다.
/// 영상을 만들지 못하면 같은 판의 이미지로 대신한다.
@MainActor
@Observable
final class FinishShareModel {
    enum Phase: Equatable {
        /// 고르는 중.
        case idle
        /// 만드는 중. 0~1.
        case making(Double)
        /// 영상도 이미지도 만들지 못했다.
        case failed
    }

    /// 이번 독서 결산.
    let data: FinishShareData
    /// 고른 시안.
    private(set) var style: FinishShareStyle
    /// 소개할 문장(`data.sentences` 안 자리). 처음은 울림이 가장 높은 문장(0).
    private(set) var quoteIndex = 0
    /// 책 표지 그림. 받기 전과 그림이 없는 책은 nil(색 표지).
    private(set) var cover: UIImage?
    private(set) var phase: Phase = .idle
    /// iOS 공유 시트에 넘길 파일. 있으면 공유 시트가 뜬다.
    var sharing: FinishShareFile?

    @ObservationIgnored private let maker: any FinishShareMaking
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let loadCoverImage: @MainActor (URL) async -> UIImage?
    /// 마지막으로 만든 파일과 그 판. 같은 판이면 다시 만들지 않는다.
    @ObservationIgnored private var made: (card: FinishShareCard, file: FinishShareFile)?

    init(
        data: FinishShareData, style: FinishShareStyle = .first, maker: any FinishShareMaking = FinishShareMaker(),
        cover: UIImage? = nil,
        loadCover: @escaping @MainActor (URL) async -> UIImage? = { await CoverImageStore.image(for: $0) },
        folder: URL? = nil
    ) {
        self.data = data
        self.style = style
        self.maker = maker
        self.cover = cover
        loadCoverImage = loadCover
        self.folder =
            folder
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("FinishShare", isDirectory: true)
    }

    /// 지금 고른 시안과 문장의 판.
    var card: FinishShareCard { FinishShareCard(style: style, data: data, quoteIndex: quoteIndex) }

    /// 시안 `style`의 판(고르기 썸네일).
    func card(for style: FinishShareStyle) -> FinishShareCard {
        FinishShareCard(style: style, data: data, quoteIndex: quoteIndex)
    }

    /// "소개할 문장" 고르기를 보이는지. 이번에 남긴 문장이 2개 이상일 때만.
    var showsQuotePicker: Bool { data.sentences.count >= FinishSharePolicy.quotePickerMinimum }

    var isMaking: Bool {
        if case .making = phase { true } else { false }
    }

    /// 만드는 중 진행(0~1). 만들지 않으면 nil.
    var progress: Double? {
        if case .making(let value) = phase { value } else { nil }
    }

    /// 버튼 아래 안내. 영상 대신 이미지를 보낼 때와 만들지 못했을 때.
    private(set) var notice: String?

    /// 시트가 뜰 때. 표지 그림이 있는 책이면 한 번 받는다.
    func loadCover() async {
        guard cover == nil, let url = data.coverURL else { return }
        let image = await loadCoverImage(url)
        // 표지 그림이 늦게 오면 흐려지며 덮는다.
        DSMotion.perform(DSMotion.fade) { cover = image }
    }

    func select(_ style: FinishShareStyle) {
        guard !isMaking else { return }
        DSMotion.perform(DSMotion.press) {
            self.style = style
            notice = nil
        }
    }

    func selectQuote(_ index: Int) {
        guard !isMaking, data.sentences.indices.contains(index) else { return }
        DSMotion.perform(DSMotion.press) {
            quoteIndex = index
            notice = nil
        }
    }

    /// "공유하기". 지금 판으로 파일을 만들고 `presents`이면 iOS 공유 시트를 띄운다. 만든 파일을 돌려준다.
    @discardableResult
    func share(presents: Bool = true) async -> FinishShareFile? {
        guard !isMaking else { return nil }
        let card = card
        if let made, made.card == card {
            if presents { sharing = made.file }
            return made.file
        }
        phase = .making(0)
        notice = nil
        let file = await make(card)
        phase = file == nil ? .failed : .idle
        if let file {
            made = (card, file)
            if case .image = file { notice = String(localized: .finishShareSheetImageFallback) }
            if presents { sharing = file }
        } else {
            notice = String(localized: .finishShareSheetFailed)
        }
        return file
    }

    private func make(_ card: FinishShareCard) async -> FinishShareFile? {
        let fileManager = FileManager.default
        // 지난번 공유 파일은 지운다. 같은 이름이라 공유 시트에 앱 이름으로 보인다.
        try? fileManager.removeItem(at: folder)
        try? fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = "insaengmunjang-\(card.style.rawValue)"
        let videoURL = folder.appendingPathComponent(name).appendingPathExtension("mp4")
        do {
            try await maker.writeVideo(card: card, cover: cover, to: videoURL) { [weak self] value in
                self?.phase = .making(value)
            }
            return .video(videoURL)
        } catch {
            try? fileManager.removeItem(at: videoURL)
            // 시트를 닫아 멈춘 것은 실패가 아니다.
            if Task.isCancelled { return nil }
        }
        let imageURL = folder.appendingPathComponent(name).appendingPathExtension("png")
        do {
            try maker.writeImage(card: card, cover: cover, to: imageURL)
            return .image(imageURL)
        } catch {
            return nil
        }
    }
}
