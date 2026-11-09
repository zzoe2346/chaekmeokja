import CoreGraphics
import Foundation
import Testing
import UniformTypeIdentifiers

@testable import Chaekmeokja

@Suite
struct PhotoProcessingTests {
    @Test(
        "CAP-04 V26 4032×3024 HEIC(문서 인식이 모서리를 줌) → JPEG, 긴 변 2048. 대조군: 1000×800 → 1000×800 그대로 / 문서 인식 실패 → 원본 비율 그대로"
    )
    func resizesToJPEG() async throws {
        let large = try #require(PhotoProcessingFixtures.pattern(width: 4032, height: 3024))
        let heic = try #require(PhotoProcessingFixtures.encode(large, as: .heic))

        let detector = CornersDocumentDetector(PhotoProcessingFixtures.insetCorners)
        let corrected = try await PhotoProcessor(detector: detector).process(heic)
        #expect(Array(corrected.jpeg.prefix(2)) == [0xFF, 0xD8])
        let correctedImage = try #require(PhotoProcessingFixtures.decoded(corrected.jpeg))
        #expect(correctedImage.type == UTType.jpeg.identifier)
        #expect(max(correctedImage.width, correctedImage.height) == 2048)
        #expect(max(corrected.pixelWidth, corrected.pixelHeight) == 2048)
        #expect(corrected.pixelWidth == correctedImage.width)
        #expect(corrected.pixelHeight == correctedImage.height)

        // 모서리가 세로로 긴 영역(가로 2016 × 세로 3024)이면 결과도 그 비율을 따른다. 보정이 쓰였는지 본다.
        let tallCorners = DocumentCorners(
            topLeft: CGPoint(x: 0.25, y: 1),
            topRight: CGPoint(x: 0.75, y: 1),
            bottomRight: CGPoint(x: 0.75, y: 0),
            bottomLeft: CGPoint(x: 0.25, y: 0)
        )
        let tall = try await PhotoProcessor(detector: CornersDocumentDetector(tallCorners)).process(heic)
        #expect(tall.pixelHeight == 2048)
        #expect(abs(tall.pixelWidth - 1365) <= 2)

        let small = try #require(PhotoProcessingFixtures.pattern(width: 1000, height: 800))
        let smallJPEG = try #require(PhotoProcessingFixtures.encode(small, as: .jpeg))
        let kept = try await PhotoProcessor(detector: NoDocumentDetector()).process(smallJPEG)
        #expect(Array(kept.jpeg.prefix(2)) == [0xFF, 0xD8])
        let keptImage = try #require(PhotoProcessingFixtures.decoded(kept.jpeg))
        #expect(keptImage.width == 1000)
        #expect(keptImage.height == 800)
        #expect(kept.pixelWidth == 1000)
        #expect(kept.pixelHeight == 800)

        let noDocument = NoDocumentDetector()
        let uncorrected = try await PhotoProcessor(detector: noDocument).process(heic)
        #expect(Array(uncorrected.jpeg.prefix(2)) == [0xFF, 0xD8])
        let uncorrectedImage = try #require(PhotoProcessingFixtures.decoded(uncorrected.jpeg))
        #expect(uncorrectedImage.width == 2048)
        #expect(uncorrectedImage.height == 1536)
        #expect(uncorrected.pixelWidth == 2048)
        #expect(uncorrected.pixelHeight == 1536)
    }

    @Test("CAP-04 V27 선명한 시험 이미지 점수 > 흐리게 한(가우시안) 같은 이미지 점수, 둘 다 0~1")
    func scoresSharpAboveBlurred() throws {
        let sharp = try #require(PhotoProcessingFixtures.pattern(width: 1600, height: 1200))
        let blurred = try #require(PhotoProcessingFixtures.gaussianBlurred(sharp, radius: 8))

        let sharpScore = PhotoProcessor.blurScore(of: sharp)
        let blurredScore = PhotoProcessor.blurScore(of: blurred)

        #expect(sharpScore > blurredScore)
        #expect((0.0...1.0).contains(sharpScore))
        #expect((0.0...1.0).contains(blurredScore))
    }
}
