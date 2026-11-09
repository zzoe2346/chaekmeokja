import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Vision

/// 문서 영역 네 모서리. Vision과 같은 정규화 좌표(0~1, 원점 왼쪽 아래).
struct DocumentCorners: Sendable, Equatable {
    var topLeft: CGPoint
    var topRight: CGPoint
    var bottomRight: CGPoint
    var bottomLeft: CGPoint
}

/// 문서 영역 인식. 진짜는 `VisionDocumentDetector`. 못 찾으면 nil.
protocol DocumentCornerDetecting: Sendable {
    func corners(in image: CGImage) async -> DocumentCorners?
}

struct ProcessedPhoto: Sendable, Equatable {
    var jpeg: Data
    var pixelWidth: Int
    var pixelHeight: Int
    /// 0~1, 클수록 선명.
    var blurScore: Double
}

enum PhotoProcessingError: Error, Equatable {
    case unreadable
}

/// 찍은 사진 전처리(spec "전처리", CAP-04). 결과는 앱 전용 폴더에만 두고 사진 앱에 저장하지 않는다(P-CAP-05).
struct PhotoProcessor: Sendable {
    /// 긴 변 최대 픽셀(spec "전처리" 2).
    static let maxLongSide: CGFloat = 2048
    static let jpegQuality: CGFloat = 0.75
    /// 흐림 점수를 재는 회색조 이미지의 긴 변.
    static let blurLongSide: CGFloat = 1024
    /// 문서 영역을 찾을 때 쓰는 이미지의 긴 변.
    static let detectionLongSide: CGFloat = 1024
    /// 라플라시안 분산을 0~1로 펴는 계산 상수(spec Decisions). 정책 값은 `blurWarnBelow`다.
    static let blurScale = 100.0

    private let detector: any DocumentCornerDetecting

    init(detector: any DocumentCornerDetecting) {
        self.detector = detector
    }

    func process(_ data: Data) async throws -> ProcessedPhoto {
        guard let source = CIImage(data: data, options: [.applyOrientationProperty: true]) else {
            throw PhotoProcessingError.unreadable
        }
        let context = CIContext()
        var image = source
        // 모서리는 정규화 좌표라 작게 줄인 이미지로 찾는다. 원본 크기 비트맵을 한 번 더 만들지 않는다.
        let detectionInput = Self.scaled(
            source.transformed(by: .init(translationX: -source.extent.minX, y: -source.extent.minY)),
            to: Self.targetSize(for: source.extent.size, longSide: Self.detectionLongSide)
        )
        if let cgImage = context.createCGImage(detectionInput, from: detectionInput.extent.integral),
            let corners = await detector.corners(in: cgImage),
            Self.isUsable(corners),
            let corrected = Self.perspectiveCorrected(source, corners: corners)
        {
            image = corrected
        }
        image = image.transformed(by: .init(translationX: -image.extent.minX, y: -image.extent.minY))
        let size = Self.targetSize(for: image.extent.size, longSide: Self.maxLongSide)
        image = Self.scaled(image, to: size).cropped(to: CGRect(origin: .zero, size: size))
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        guard
            let jpeg = context.jpegRepresentation(
                of: image,
                colorSpace: colorSpace,
                options: [
                    CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String):
                        Self.jpegQuality
                ]
            ),
            let rendered = context.createCGImage(image, from: image.extent)
        else {
            throw PhotoProcessingError.unreadable
        }
        return ProcessedPhoto(
            jpeg: jpeg,
            pixelWidth: rendered.width,
            pixelHeight: rendered.height,
            blurScore: Self.blurScore(of: rendered)
        )
    }

    /// 회색조, 긴 변 1024px로 줄인 뒤 라플라시안 분산 `v`, `v / (v + 100)`.
    static func blurScore(of image: CGImage) -> Double {
        let longSide = CGFloat(max(image.width, image.height))
        let scale = min(1, blurLongSide / max(longSide, 1))
        let width = max(3, Int((CGFloat(image.width) * scale).rounded()))
        let height = max(3, Int((CGFloat(image.height) * scale).rounded()))
        var pixels = [UInt8](repeating: 0, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let context = CGContext(
                    data: buffer.baseAddress,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: width,
                    space: CGColorSpaceCreateDeviceGray(),
                    bitmapInfo: CGImageAlphaInfo.none.rawValue
                )
            else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return 0 }
        var sum = 0.0
        var sumOfSquares = 0.0
        var count = 0.0
        for y in 1..<(height - 1) {
            for x in 1..<(width - 1) {
                let center = Int(pixels[y * width + x])
                let laplacian =
                    Int(pixels[(y - 1) * width + x]) + Int(pixels[(y + 1) * width + x])
                    + Int(pixels[y * width + x - 1]) + Int(pixels[y * width + x + 1]) - 4 * center
                let value = Double(laplacian)
                sum += value
                sumOfSquares += value * value
                count += 1
            }
        }
        guard count > 0 else { return 0 }
        let mean = sum / count
        let variance = max(0, sumOfSquares / count - mean * mean)
        return variance / (variance + blurScale)
    }

    /// 문서 영역이 사진의 이 비율보다 작거나, 결과의 짧은 변이 긴 변의 이 비율보다 짧으면 보정하지 않고 원본을 쓴다.
    /// 잘못 찾은 모서리로 한 줄짜리 이미지가 나오지 않게 하는 계산 상수다.
    static let minCornerArea: CGFloat = 0.05
    static let minCornerAspect: CGFloat = 0.2

    static func isUsable(_ corners: DocumentCorners) -> Bool {
        let points = [corners.topLeft, corners.topRight, corners.bottomRight, corners.bottomLeft]
        guard points.allSatisfy({ (-0.01...1.01).contains($0.x) && (-0.01...1.01).contains($0.y) }) else {
            return false
        }
        var twiceArea: CGFloat = 0
        for index in points.indices {
            let a = points[index]
            let b = points[(index + 1) % points.count]
            twiceArea += a.x * b.y - b.x * a.y
        }
        guard abs(twiceArea) / 2 >= minCornerArea else { return false }
        func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
        let width = max(distance(corners.topLeft, corners.topRight), distance(corners.bottomLeft, corners.bottomRight))
        let height = max(distance(corners.topLeft, corners.bottomLeft), distance(corners.topRight, corners.bottomRight))
        guard max(width, height) > 0 else { return false }
        return min(width, height) / max(width, height) >= minCornerAspect
    }

    private static func perspectiveCorrected(_ image: CIImage, corners: DocumentCorners) -> CIImage? {
        let extent = image.extent
        func point(_ normalized: CGPoint) -> CIVector {
            CIVector(
                x: extent.minX + normalized.x * extent.width,
                y: extent.minY + normalized.y * extent.height
            )
        }
        guard let filter = CIFilter(name: "CIPerspectiveCorrection") else { return nil }
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(point(corners.topLeft), forKey: "inputTopLeft")
        filter.setValue(point(corners.topRight), forKey: "inputTopRight")
        filter.setValue(point(corners.bottomRight), forKey: "inputBottomRight")
        filter.setValue(point(corners.bottomLeft), forKey: "inputBottomLeft")
        guard let output = filter.outputImage, output.extent.width >= 1, output.extent.height >= 1 else { return nil }
        return output
    }

    /// 긴 변이 `longSide`를 넘으면 비율을 지켜 줄인 정수 크기. 작으면 그대로(반올림한 정수).
    static func targetSize(for size: CGSize, longSide: CGFloat) -> CGSize {
        let current = max(size.width, size.height)
        let scale = current > longSide ? longSide / current : 1
        return CGSize(
            width: max(1, (size.width * scale).rounded()),
            height: max(1, (size.height * scale).rounded())
        )
    }

    /// 원점이 0인 이미지를 정확히 `size`로 줄인다(Lanczos). 같은 크기면 그대로.
    private static func scaled(_ image: CIImage, to size: CGSize) -> CIImage {
        let extent = image.extent
        guard extent.width > 0, extent.height > 0, size != extent.size else { return image }
        let scaleY = size.height / extent.height
        let scaleX = size.width / extent.width
        guard let filter = CIFilter(name: "CILanczosScaleTransform") else {
            return image.transformed(by: .init(scaleX: scaleX, y: scaleY))
        }
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(scaleY, forKey: kCIInputScaleKey)
        filter.setValue(scaleX / scaleY, forKey: kCIInputAspectRatioKey)
        guard let output = filter.outputImage else { return image }
        return output.transformed(by: .init(translationX: -output.extent.minX, y: -output.extent.minY))
    }
}

/// Vision 문서 영역 인식.
struct VisionDocumentDetector: DocumentCornerDetecting {
    func corners(in image: CGImage) async -> DocumentCorners? {
        let request = VNDetectDocumentSegmentationRequest()
        let handler = VNImageRequestHandler(cgImage: image)
        do {
            try handler.perform([request])
        } catch {
            return nil
        }
        guard let observation = request.results?.first else { return nil }
        return DocumentCorners(
            topLeft: observation.topLeft,
            topRight: observation.topRight,
            bottomRight: observation.bottomRight,
            bottomLeft: observation.bottomLeft
        )
    }
}
