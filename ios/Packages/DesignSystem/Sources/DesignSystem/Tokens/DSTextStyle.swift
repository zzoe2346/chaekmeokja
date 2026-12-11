import SwiftUI

/// 글자 역할. 화면은 `.font(...)`로 글꼴을 고르지 않고 `.dsTextStyle(_:)`로 역할을 쓴다(`FontSourceTests`).
/// 역할의 글꼴은 그 역할로 묶인 화면 글꼴 중 가장 많이 쓰던 것이다. 큰 제목만 본명조 SemiBold로, 크기는 시스템 큰 제목(34)에 맞춘다.
/// 탭 윗줄 제목은 본명조 900을 24로 쓴다. 홈의 앱 이름(`AppWordmark`)과 같은 굵기다.
/// 문장 본문은 `.sentenceStyle(...)`를 쓴다.
/// 아무 역할도 붙이지 않은 글은 시스템 기본(`.body`)이다.
public enum DSTextStyle: CaseIterable, Equatable, Sendable {
    /// 큰 제목. 로그인의 앱 이름, 독서 요약 제목. 본명조 SemiBold, 시스템 큰 제목과 같은 크기.
    case brandTitle
    /// 탭 제목. 서재, 문장, 해보기, 기록 윗줄 왼쪽 제목. 본명조 900 24, 글자 크기 설정은 `title2`를 따른다.
    /// 900 글꼴 파일에는 탭 제목과 앱 이름 글자만 있으므로 다른 글에는 쓰지 않는다(책 제목은 `coverTitle`).
    case tabTitle
    /// 표지 책 제목. 홈 히어로의 큰 책 제목. 본명조 SemiBold 24, 글자 크기 설정은 `title2`를 따른다.
    case coverTitle
    /// 화면 제목. 내비게이션 바가 없는 화면과 시트의 머리 제목, 큰 카드 제목.
    case screenTitle
    /// 섹션 제목. 카드와 시트 안에서 칸 하나에 붙는 이름.
    case sectionTitle
    /// 항목 제목. 목록 한 줄의 이름(책 제목, 해보기 문구), 작은 판의 제목.
    case itemTitle
    /// 본문. 제목 아래 설명, 줄 안의 보조 글. 시스템 기본(`.body`)보다 한 단계 작다. 기본 크기 글은 역할을 붙이지 않는다.
    case body
    /// 출처와 메타. 책 이름과 쪽, 날짜, 개수.
    case meta
    /// 안내. 버튼 가까이의 안내 글, 에러 문구, 입력 칸 아래 글.
    case note
    /// 숫자. 요약의 큰 숫자, 시간.
    case number
    /// 시계. 독서 중 가운데 큰 시간. 숫자 폭이 같아 초가 바뀌어도 글자가 흔들리지 않는다.
    /// 가장 큰 접근성 글자의 숫자 역할보다 커서 글자 크기 설정을 따르지 않는다.
    case timer

    // 한 장 결산(독서 끝 요약) 글자 역할. 크기는 캔버스 시안 DA1이다.
    // 큰 숫자 둘(`wrapHero`, `wrapHeroUnit`)만 고정 크기이고, 나머지는 시스템 텍스트 스타일이라 글자 크기 설정을 따른다.
    /// 큰 숫자 아래 "문장 N개를 남겼어요". 20 Bold(`title3`).
    case wrapTitle
    /// 울림 줄과 인생문장 카드의 별. 12 Bold(`caption`).
    case wrapBarName
    /// 결산 머리 큰 숫자(읽은 분). 76 Heavy, 숫자 폭 같음. 한 화면에 들어가게 글자 크기 설정을 따르지 않는다.
    case wrapHero
    /// 큰 숫자 뒤 "분 읽고". 24 Semibold.
    case wrapHeroUnit

    /// 첫 화면 제목 "나의 인생문장을 모아요.". 28 Regular(`title`).
    case heroTitle
    /// 첫 화면 제목 안의 "인생문장". 28 Heavy(`title`). 한글 시스템 글꼴에서 가장 굵은 굵기다.
    case heroEmphasis
    /// 첫 화면 제목 아래 명문장. 17 Regular(`body`).
    case heroBody

    public var font: Font {
        switch self {
        case .brandTitle: DSFont.serif(.semibold, size: 34, relativeTo: .largeTitle)
        case .tabTitle: DSFont.serif(.black, size: 24, relativeTo: .title2)
        case .coverTitle: DSFont.serif(.semibold, size: 24, relativeTo: .title2)
        case .screenTitle: .title2.bold()
        case .sectionTitle: .footnote.weight(.semibold)
        case .itemTitle: .headline
        case .body: .subheadline
        case .meta: .caption
        case .note: .footnote
        case .number: .title.bold()
        case .timer: .system(size: 64, weight: .semibold).monospacedDigit()
        case .wrapTitle: .title3.bold()
        case .wrapBarName: .caption.bold()
        case .wrapHero: .system(size: 76, weight: .heavy).monospacedDigit()
        case .wrapHeroUnit: .system(size: 24, weight: .semibold)
        case .heroTitle: .title
        case .heroEmphasis: .title.weight(.heavy)
        case .heroBody: .body
        }
    }

    /// 컴포넌트 보기의 칸 이름.
    var title: String {
        switch self {
        case .brandTitle: "큰 제목"
        case .tabTitle: "탭 제목"
        case .coverTitle: "표지 책 제목"
        case .screenTitle: "화면 제목"
        case .sectionTitle: "섹션 제목"
        case .itemTitle: "항목 제목"
        case .body: "본문"
        case .meta: "출처와 메타"
        case .note: "안내"
        case .number: "숫자"
        case .timer: "시계"
        case .wrapTitle: "결산 머리 줄"
        case .wrapBarName: "결산 별"
        case .wrapHero: "결산 큰 숫자"
        case .wrapHeroUnit: "결산 큰 숫자 단위"
        case .heroTitle: "첫 화면 제목"
        case .heroEmphasis: "첫 화면 제목 강조"
        case .heroBody: "첫 화면 문장"
        }
    }
}

extension View {
    /// 글자 역할의 글꼴을 입힌다. 색은 쓰는 곳이 정한다.
    public func dsTextStyle(_ style: DSTextStyle) -> some View {
        // 글꼴을 직접 고르는 곳은 앱에서 여기 하나다. `FontSourceTests`가 같은 셈으로 이 줄을 찾는다.
        self.font(.dsTextStyle(style))
    }
}

extension Font {
    /// 글자 역할의 글꼴. 화면은 `.dsTextStyle(_:)`를 쓴다.
    static func dsTextStyle(_ style: DSTextStyle) -> Font {
        style.font
    }
}
