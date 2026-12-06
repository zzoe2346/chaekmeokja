import AVFoundation
import DesignSystem
import SwiftUI
import UIKit

/// 결산 공유 파일. 영상을 만들지 못하면 같은 판의 이미지다.
enum FinishShareFile: Equatable, Sendable, Identifiable {
    case video(URL)
    case image(URL)

    var id: URL { url }

    var url: URL {
        switch self {
        case .video(let url), .image(let url): url
        }
    }
}

/// 공유 파일 만들기. 화면 모델 테스트는 가짜로 바꾼다.
@MainActor
protocol FinishShareMaking {
    /// 판을 영상(MP4)으로 쓴다. `progress`는 0~1.
    func writeVideo(
        card: FinishShareCard, cover: UIImage?, to url: URL, progress: @MainActor (Double) -> Void
    ) async throws
    /// 판의 대표 프레임을 PNG로 쓴다.
    func writeImage(card: FinishShareCard, cover: UIImage?, to url: URL) throws
}

enum FinishShareError: Error, Equatable {
    case writerUnavailable
    case frameFailed
    case writeFailed
}

/// 기기 안에서 판을 그려 파일로 쓴다. 프레임마다 `ImageRenderer`로 그리고 `AVAssetWriter`로 H.264 영상을 만든다.
/// 서버를 부르지 않고, 문장 본문을 어디에도 남기지 않는다(파일 안 그림뿐).
@MainActor
struct FinishShareMaker: FinishShareMaking {
    /// 영상 길이. nil이면 시안마다 정한 길이(`FinishSharePolicy.duration`). 테스트가 짧게 바꾼다.
    var duration: Double?
    var framesPerSecond: Int32 = FinishSharePolicy.framesPerSecond

    func writeVideo(
        card: FinishShareCard, cover: UIImage?, to url: URL, progress: @MainActor (Double) -> Void
    ) async throws {
        let duration = duration ?? FinishSharePolicy.duration(card.style)
        try? FileManager.default.removeItem(at: url)
        let size = FinishSharePolicy.pixelSize
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else {
            throw FinishShareError.writerUnavailable
        }
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height),
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: FinishSharePolicy.bitRate],
        ]
        guard writer.canApply(outputSettings: settings, forMediaType: .video) else {
            throw FinishShareError.writerUnavailable
        }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: Int(size.width),
                kCVPixelBufferHeightKey as String: Int(size.height),
            ])
        guard writer.canAdd(input) else { throw FinishShareError.writerUnavailable }
        writer.add(input)
        guard writer.startWriting() else { throw FinishShareError.writeFailed }
        writer.startSession(atSourceTime: .zero)

        let frameCount = max(1, Int((duration * Double(framesPerSecond)).rounded()))
        for index in 0..<frameCount {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(for: .milliseconds(5))
            }
            try Task.checkCancellation()
            let time = Double(index) / Double(framesPerSecond)
            guard let image = Self.frame(card: card, cover: cover, time: time),
                let pool = adaptor.pixelBufferPool,
                let buffer = Self.pixelBuffer(from: image, pool: pool)
            else {
                writer.cancelWriting()
                throw FinishShareError.frameFailed
            }
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(index), timescale: framesPerSecond))
            else {
                writer.cancelWriting()
                throw FinishShareError.writeFailed
            }
            progress(Double(index + 1) / Double(frameCount))
            // 미리보기가 계속 움직이게 한 프레임마다 메인 스레드를 비운다.
            await Task.yield()
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: Int64(frameCount), timescale: framesPerSecond))
        await writer.finishWriting()
        guard writer.status == .completed else { throw FinishShareError.writeFailed }
    }

    func writeImage(card: FinishShareCard, cover: UIImage?, to url: URL) throws {
        guard let image = Self.frame(card: card, cover: cover, time: FinishSharePolicy.posterTime(card.style)),
            let data = UIImage(cgImage: image).pngData()
        else { throw FinishShareError.frameFailed }
        try data.write(to: url, options: .atomic)
    }

    /// 판 한 장을 영상 픽셀 크기로 그린다.
    static func frame(card: FinishShareCard, cover: UIImage?, time: Double) -> CGImage? {
        let renderer = ImageRenderer(content: FinishShareCanvas(card: card, cover: cover, time: time))
        renderer.proposedSize = ProposedViewSize(FinishSharePolicy.canvas)
        renderer.scale = FinishSharePolicy.renderScale
        renderer.isOpaque = true
        return renderer.cgImage
    }

    private static func pixelBuffer(from image: CGImage, pool: CVPixelBufferPool) -> CVPixelBuffer? {
        var made: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made) == kCVReturnSuccess, let buffer = made else {
            return nil
        }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        let width = CVPixelBufferGetWidth(buffer)
        let height = CVPixelBufferGetHeight(buffer)
        guard
            let context = CGContext(
                data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return buffer
    }
}
