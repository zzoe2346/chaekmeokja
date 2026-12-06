import AVFoundation
import Foundation
import Testing
import UIKit

@testable import Chaekmeokja

/// 결산 공유 영상 쓰기: 기기 안에서 판을 그려 세로 9:16 MP4를 만들고, 영상을 만들지 못하면 같은 판의 PNG로 대신한다.
@MainActor
@Suite
struct FinishShareVideoTests {
    private static func folder() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(
            "finish-share-test-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func card(_ style: FinishShareStyle) -> FinishShareCard {
        FinishShareCard(style: style, data: FinishShareFixtures.data)
    }

    /// 영상 파일의 화면 크기와 길이(초).
    private static func probe(_ url: URL) async throws -> (size: CGSize, seconds: Double) {
        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let size = try await track.load(.naturalSize)
        let duration = try await asset.load(.duration)
        return (size, duration.seconds)
    }

    @Test(
        "FINISH-SHARE V5 시안 여섯을 정한 길이로 쓰기 → 각 MP4가 1080×1920(세로 9:16), 길이는 시안마다 본 장면(S1 7.5, S4 6)에 끝 장면 1.8초를 더한 값(S1 9.3, S4 7.8). 대조군: 길이 1초를 주면 1초",
        .timeLimit(.minutes(5))
    )
    func everyStyleWritesPortraitVideoOfPolicyLength() async throws {
        #expect(FinishSharePolicy.pixelSize == CGSize(width: 1080, height: 1920))
        #expect(FinishSharePolicy.boardLength(.s1) == 7.5)
        #expect(FinishSharePolicy.boardLength(.s4) == 6)
        #expect(abs(FinishSharePolicy.duration(.s1) - 9.3) < 0.001)
        #expect(abs(FinishSharePolicy.duration(.s4) - 7.8) < 0.001)
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }

        for style in FinishShareStyle.allCases {
            let length = FinishSharePolicy.duration(style)
            #expect(length > 7.79 && length < 9.31, "\(style)")
            let url = folder.appendingPathComponent("\(style.rawValue).mp4")
            var progress: [Double] = []
            try await FinishShareMaker().writeVideo(card: Self.card(style), cover: nil, to: url) {
                progress.append($0)
            }
            let video = try await Self.probe(url)
            #expect(video.size == CGSize(width: 1080, height: 1920), "\(style)")
            #expect(abs(video.seconds - length) < 0.05, "\(style) \(video.seconds)")
            #expect(progress.last == 1, "\(style)")
            #expect(progress == progress.sorted(), "\(style)")
        }

        // 대조군: 다른 길이를 주면 그 길이가 된다.
        let short = folder.appendingPathComponent("short.mp4")
        try await FinishShareMaker(duration: 1).writeVideo(card: Self.card(.s3), cover: nil, to: short) { _ in }
        #expect(abs(try await Self.probe(short).seconds - 1) < 0.05)
    }

    @Test(
        "FINISH-SHARE V6 대표 프레임 PNG 쓰기 → 시안 여섯 모두 1080×1920 그림. 표지 그림이 있어도 같은 크기"
    )
    func writesPortraitImage() throws {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let cover = FinishShareFixtures.coverImage()
        #expect(cover != nil)
        let variants: [(name: String, image: UIImage?)] = [("plain", nil), ("cover", cover)]
        for style in FinishShareStyle.allCases {
            for (name, image) in variants {
                let url = folder.appendingPathComponent("\(style.rawValue)-\(name).png")
                try FinishShareMaker().writeImage(card: Self.card(style), cover: image, to: url)
                let written = try #require(UIImage(contentsOfFile: url.path), "\(style) \(name)")
                #expect(written.cgImage?.width == 1080, "\(style) \(name)")
                #expect(written.cgImage?.height == 1920, "\(style) \(name)")
            }
        }
    }
}
