import DesignSystem
import SwiftUI
import UIKit

/// 원본 사진 확대 보기(QA2-17). 두 손가락으로 키우고, 키운 채 끌어 옮기고, 두 번 눌러 2배와 원래 크기를 오간다.
/// S13 문장 상세와 S08 되짚어 보기 원본 보기가 같이 쓴다.
struct ZoomableImage: View {
    let image: UIImage
    /// 키운 상태인지 알린다. 시트에서 끌어 닫기를 막을 때 쓴다.
    @Binding var isZoomed: Bool

    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View {
        GeometryReader { proxy in
            let fitted = ZoomMath.fittedSize(image: image.size, in: proxy.size)
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: proxy.size.width, height: proxy.size.height)
                .scaleEffect(scale)
                .offset(offset)
                .contentShape(.rect)
                .gesture(
                    MagnifyGesture()
                        .onChanged { value in
                            scale = ZoomMath.clampScale(lastScale * value.magnification)
                            offset = ZoomMath.clampOffset(
                                lastOffset, scale: scale, fitted: fitted, container: proxy.size)
                        }
                        .onEnded { _ in settle(fitted: fitted, container: proxy.size) }
                )
                .simultaneousGesture(
                    DragGesture()
                        .onChanged { value in
                            let moved = CGSize(
                                width: lastOffset.width + value.translation.width,
                                height: lastOffset.height + value.translation.height
                            )
                            offset = ZoomMath.clampOffset(moved, scale: scale, fitted: fitted, container: proxy.size)
                        }
                        .onEnded { _ in lastOffset = offset },
                    // 원래 크기에서는 끌기를 받지 않아 시트의 끌어 닫기가 그대로 된다.
                    including: scale > 1 ? .all : .subviews
                )
                .onTapGesture(count: 2) { location in
                    DSMotion.perform(DSMotion.press) {
                        if scale > 1 {
                            reset()
                        } else {
                            scale = ZoomMath.doubleTapScale
                            lastScale = scale
                            offset = ZoomMath.offset(
                                focusing: location, scale: scale, fitted: fitted, container: proxy.size)
                            lastOffset = offset
                        }
                    }
                    isZoomed = scale > 1
                }
                .accessibilityAddTraits(.isImage)
                .accessibilityAction(
                    named: scale > 1 ? String(localized: .highlightZoomReset) : String(localized: .highlightZoomIn)
                ) {
                    if scale > 1 {
                        reset()
                    } else {
                        scale = ZoomMath.doubleTapScale
                        lastScale = scale
                    }
                    isZoomed = scale > 1
                }
        }
    }

    private func settle(fitted: CGSize, container: CGSize) {
        lastScale = scale
        if scale <= 1 {
            DSMotion.perform(DSMotion.press) { reset() }
        } else {
            offset = ZoomMath.clampOffset(offset, scale: scale, fitted: fitted, container: container)
            lastOffset = offset
        }
        isZoomed = scale > 1
    }

    private func reset() {
        scale = 1
        lastScale = 1
        offset = .zero
        lastOffset = .zero
    }
}

/// 확대 보기의 계산. 화면 없이 시험할 수 있게 따로 둔다.
enum ZoomMath {
    static let maxScale: CGFloat = 4
    static let doubleTapScale: CGFloat = 2

    static func clampScale(_ value: CGFloat) -> CGFloat {
        min(max(value, 1), maxScale)
    }

    /// 화면에 맞춰 줄인(scaledToFit) 사진의 크기.
    static func fittedSize(image: CGSize, in container: CGSize) -> CGSize {
        guard image.width > 0, image.height > 0, container.width > 0, container.height > 0 else { return .zero }
        let ratio = min(container.width / image.width, container.height / image.height)
        return CGSize(width: image.width * ratio, height: image.height * ratio)
    }

    /// 사진 가장자리가 화면 안쪽으로 들어오지 않게 옮김 거리를 자른다.
    static func clampOffset(_ offset: CGSize, scale: CGFloat, fitted: CGSize, container: CGSize) -> CGSize {
        let maxX = max(0, (fitted.width * scale - container.width) / 2)
        let maxY = max(0, (fitted.height * scale - container.height) / 2)
        return CGSize(
            width: min(max(offset.width, -maxX), maxX),
            height: min(max(offset.height, -maxY), maxY)
        )
    }

    /// 두 번 누른 곳이 화면 가운데 쪽으로 오도록 키운 뒤 옮김 거리.
    static func offset(focusing point: CGPoint, scale: CGFloat, fitted: CGSize, container: CGSize) -> CGSize {
        let center = CGPoint(x: container.width / 2, y: container.height / 2)
        let raw = CGSize(
            width: (center.x - point.x) * (scale - 1),
            height: (center.y - point.y) * (scale - 1)
        )
        return clampOffset(raw, scale: scale, fitted: fitted, container: container)
    }
}
