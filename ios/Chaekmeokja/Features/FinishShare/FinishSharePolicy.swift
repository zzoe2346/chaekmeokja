import CoreGraphics
import Foundation

/// 결산 공유 영상의 정한 값. 영상은 기기 안에서만 만들고 서버 정책이 아니므로 `GET /app-config`로 받지 않고 여기 한 곳에 둔다.
enum FinishSharePolicy {
    /// 시안마다 본 장면 길이(초). 시안 원본의 한 바퀴 길이 그대로다.
    static func boardLength(_ style: FinishShareStyle) -> Double {
        switch style {
        case .s1: 7.5
        case .s2: 6.5
        case .s3: 7.5
        case .s4: 6
        case .s5: 7.5
        case .s6: 6.5
        }
    }

    /// 본 장면 뒤에 붙는 끝 장면(앱 아이콘, 앱 이름, App Store 검색 안내) 길이(초).
    static let outroLength = 1.8

    /// 영상 길이(초). 본 장면 + 끝 장면. 인스타그램 스토리 한 장(15초) 안이다.
    static func duration(_ style: FinishShareStyle) -> Double { boardLength(style) + outroLength }

    /// 대표 프레임(영상 대신 이미지로 보낼 때와 시안 썸네일)의 시각. 본 장면이 끝에서 사라지기(0.25초) 전, 모든 글이 다 보이는 때.
    static func posterTime(_ style: FinishShareStyle) -> Double { boardLength(style) - 0.4 }

    /// 초당 프레임.
    static let framesPerSecond: Int32 = 30
    /// 그리는 판 크기(pt). 세로 9:16.
    static let canvas = CGSize(width: 360, height: 640)
    /// 판을 영상 픽셀로 키우는 배율. 360×640pt → 1080×1920px.
    static let renderScale: CGFloat = 3
    /// 영상 픽셀 크기.
    static var pixelSize: CGSize {
        CGSize(width: canvas.width * renderScale, height: canvas.height * renderScale)
    }
    /// H.264 비트레이트(bps).
    static let bitRate = 8_000_000
    /// 판에 넣는 문장의 가장 긴 글자 수. 넘으면 잘라 "…"를 붙인다.
    static let maxQuoteCharacters = 100
    /// 긴 문장을 판에 맞게 줄일 때 가장 작은 배율.
    static let minQuoteScale: CGFloat = 0.5
    /// 결산 숫자 칸 수의 위 끝(읽은 시간, 남긴 문장, 찍은 쪽, 해볼 것 중 0이 아닌 앞의 것).
    static let maxStats = 3
    /// "소개할 문장" 고르기를 보이는 문장 수의 아래 끝.
    static let quotePickerMinimum = 2
}
