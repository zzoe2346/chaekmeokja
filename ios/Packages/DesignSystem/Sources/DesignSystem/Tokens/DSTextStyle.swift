import SwiftUI

/// 글자 역할. 화면은 `.font(...)`로 글꼴을 고르지 않고 `.dsTextStyle(_:)`로 역할을 쓴다(`FontSourceTests`).
/// 역할의 글꼴은 그 역할로 묶인 화면 글꼴 중 가장 많이 쓰던 것이다(SEO-202). 큰 제목만 본명조 SemiBold로, 크기는 시스템 큰 제목(34)에 맞춘다(SEO-227).
/// 탭 윗줄 제목은 같은 본명조를 24로 줄여 쓴다(SEO-252).
/// 문장 본문은 `.sentenceStyle(...)`를 쓴다.
/// 아무 역할도 붙이지 않은 글은 시스템 기본(`.body`)이다.
public enum DSTextStyle: CaseIterable, Equatable, Sendable {
    /// 큰 제목. 로그인의 앱 이름, 독서 요약 제목. 본명조 SemiBold, 시스템 큰 제목과 같은 크기.
    case brandTitle
    /// 탭 제목. 서재, 내 문장, 해보기 윗줄 왼쪽 제목(SEO-252). 본명조 SemiBold 24, 글자 크기 설정은 `title2`를 따른다.
    case tabTitle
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
    /// 시계. 독서 중 가운데 큰 시간(SEO-232). 숫자 폭이 같아 초가 바뀌어도 글자가 흔들리지 않는다.
    /// 가장 큰 접근성 글자의 숫자 역할보다 커서 글자 크기 설정을 따르지 않는다.
    case timer

    // 결산 장(독서 끝 요약) 글자 역할. 크기·굵기는 시제품(`FlowPrototypeView` WrapStage) 그대로다.
    // 큰 숫자 둘(`wrapHero`, `wrapHeroUnit`)만 고정 크기이고, 나머지는 같은 크기의 시스템 텍스트 스타일이라 글자 크기 설정을 따른다.
    /// 결산 장 제목과 해보기 카드 글. 20 Bold(`title3`).
    case wrapTitle
    /// 울림 막대 위 개수. 20 Black(`title3`).
    case wrapCount
    /// 울림 막대 아래 이름. 12 Bold(`caption`).
    case wrapBarName
    /// 첫 장 큰 숫자(읽은 분). 120 Black, 숫자 폭 같음. 화면보다 커서 글자 크기 설정을 따르지 않는다.
    case wrapHero
    /// 큰 숫자 뒤 단위 "분". 40 Black.
    case wrapHeroUnit
    /// 결산 장 "마치기" 캡슐 글. 17 Heavy(`body`).
    case wrapButton

    public var font: Font {
        switch self {
        case .brandTitle: DSFont.serif(.semibold, size: 34, relativeTo: .largeTitle)
        case .tabTitle: DSFont.serif(.semibold, size: 24, relativeTo: .title2)
        case .screenTitle: .title2.bold()
        case .sectionTitle: .footnote.weight(.semibold)
        case .itemTitle: .headline
        case .body: .subheadline
        case .meta: .caption
        case .note: .footnote
        case .number: .title.bold()
        case .timer: .system(size: 64, weight: .semibold).monospacedDigit()
        case .wrapTitle: .title3.bold()
        case .wrapCount: .title3.weight(.black)
        case .wrapBarName: .caption.bold()
        case .wrapHero: .system(size: 120, weight: .black).monospacedDigit()
        case .wrapHeroUnit: .system(size: 40, weight: .black)
        case .wrapButton: .body.weight(.heavy)
        }
    }

    /// 컴포넌트 보기의 칸 이름.
    var title: String {
        switch self {
        case .brandTitle: "큰 제목"
        case .tabTitle: "탭 제목"
        case .screenTitle: "화면 제목"
        case .sectionTitle: "섹션 제목"
        case .itemTitle: "항목 제목"
        case .body: "본문"
        case .meta: "출처와 메타"
        case .note: "안내"
        case .number: "숫자"
        case .timer: "시계"
        case .wrapTitle: "결산 장 제목"
        case .wrapCount: "결산 막대 숫자"
        case .wrapBarName: "결산 막대 이름"
        case .wrapHero: "결산 큰 숫자"
        case .wrapHeroUnit: "결산 큰 숫자 단위"
        case .wrapButton: "결산 마치기"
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

// MARK: - 연출 글자 역할(SEO-284)

/// 울림 장과 인생문장 순간처럼 한 장 가득 보이는 연출 화면의 글자 역할. 크기와 굵기는 시제품(`FlowPrototypeView`) 값이다.
/// 한 장 안에서 크기가 맞물려 있어 글자 크기 설정을 따르지 않는다. 넘치면 쓰는 곳이 줄인다(`minimumScaleFactor`).
/// 화면은 `DSTextStyle`처럼 `.dsTextStyle(_:)`로 쓴다.
public enum DSStageTextStyle: CaseIterable, Equatable, Sendable {
    /// 울림 단계 이름(머묾, 인생문장). 아주 굵고 크게.
    case levelName
    /// 고르기 전 단계 이름 자리("끌어올려 보세요").
    case levelPrompt
    /// 장 머리(몇 번째 장), 인생문장 순간의 윗줄.
    case stageMeta
    /// 단계 뜻.
    case stageDetail
    /// 아래 안내 한 줄, 인생문장 순간의 버튼 위 안내.
    case stageHint
    /// 감정 칩 이름.
    case chip
    /// 연출 화면의 꽉 찬 버튼(다음 문장, 감정 고르기).
    case stageButton
    /// 인생문장 순간 제목.
    case lifeTitle
    /// 인생문장 카드 날짜.
    case lifeDate

    public var font: Font {
        switch self {
        case .levelName: .system(size: 42, weight: .black)
        case .levelPrompt: .system(size: 28, weight: .black)
        case .stageMeta: .system(size: 15, weight: .semibold)
        case .stageDetail: .system(size: 15)
        case .stageHint: .system(size: 13)
        case .chip: .system(size: 15, weight: .bold)
        case .stageButton: .system(size: 17, weight: .heavy)
        case .lifeTitle: .system(size: 46, weight: .black)
        case .lifeDate: .system(size: 13)
        }
    }
}

extension View {
    /// 연출 글자 역할의 글꼴을 입힌다. 색은 쓰는 곳이 정한다.
    public func dsTextStyle(_ style: DSStageTextStyle) -> some View {
        self.font(style.font)
    }
}
