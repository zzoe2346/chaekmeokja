import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Synchronization
import UniformTypeIdentifiers

@testable import Chaekmeokja

/// 전처리 테스트가 쓰는 문서 인식 가짜와 시험 이미지 도우미. 이미지는 모두 코드로 그린 무늬다.

/// 늘 같은 네 모서리를 주는 문서 인식 가짜. 받은 이미지 크기를 남긴다.
final class CornersDocumentDetector: DocumentCornerDetecting, Sendable {
    private let result: DocumentCorners
    private let sizes = Mutex<[CGSize]>([])

    init(_ corners: DocumentCorners) {
        self.result = corners
    }

    /// `corners(in:)`가 받은 이미지 크기, 받은 순서대로.
    var receivedSizes: [CGSize] {
        sizes.withLock { $0 }
    }

    func corners(in image: CGImage) async -> DocumentCorners? {
        sizes.withLock { $0.append(CGSize(width: image.width, height: image.height)) }
        return result
    }
}

/// 문서 영역을 못 찾는(늘 nil) 문서 인식 가짜.
final class NoDocumentDetector: DocumentCornerDetecting, Sendable {
    private let count = Mutex(0)

    /// `corners(in:)`가 불린 횟수.
    var callCount: Int {
        count.withLock { $0 }
    }

    func corners(in image: CGImage) async -> DocumentCorners? {
        count.withLock { $0 += 1 }
        return nil
    }
}

enum PhotoProcessingFixtures {
    /// 가장자리에서 5%씩 들어온 네 모서리(정규화 좌표, 원점 왼쪽 아래).
    static let insetCorners = DocumentCorners(
        topLeft: CGPoint(x: 0.05, y: 0.95),
        topRight: CGPoint(x: 0.95, y: 0.95),
        bottomRight: CGPoint(x: 0.95, y: 0.05),
        bottomLeft: CGPoint(x: 0.05, y: 0.05))

    /// 흰 바탕에 검은 체크무늬와 가는 가로줄(글자 줄 같은 경계)을 그린 이미지.
    static func pattern(width: Int, height: Int) -> CGImage? {
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
        let cell = max(width, height) / 40
        var row = 0
        while row * cell < height / 2 {
            var column = 0
            while column * cell < width {
                if (row + column) % 2 == 0 {
                    context.fill(CGRect(x: column * cell, y: row * cell, width: cell, height: cell))
                }
                column += 1
            }
            row += 1
        }
        var y = height / 2 + 4
        while y < height {
            var x = 8
            while x < width - 8 {
                context.fill(CGRect(x: x, y: y, width: 3, height: 6))
                x += 5
            }
            y += 12
        }
        return context.makeImage()
    }

    /// 이미지를 주어진 형식(`UTType.heic`, `UTType.jpeg`)으로 인코딩한다.
    static func encode(_ image: CGImage, as type: UTType) -> Data? {
        let data = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(
                data, type.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    /// 같은 이미지를 가우시안으로 흐리게 한 것. 크기는 그대로다.
    static func gaussianBlurred(_ image: CGImage, radius: Double) -> CGImage? {
        let input = CIImage(cgImage: image)
        guard let filter = CIFilter(name: "CIGaussianBlur") else { return nil }
        filter.setValue(input.clampedToExtent(), forKey: kCIInputImageKey)
        filter.setValue(radius, forKey: kCIInputRadiusKey)
        guard let output = filter.outputImage?.cropped(to: input.extent) else { return nil }
        return CIContext().createCGImage(output, from: input.extent)
    }

    /// 데이터를 읽은 형식과 픽셀 크기. 못 읽으면 nil.
    static func decoded(_ data: Data) -> (type: String, width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let type = CGImageSourceGetType(source) as String?,
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        return (type, image.width, image.height)
    }
}
