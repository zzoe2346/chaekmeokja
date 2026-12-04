import CoreGraphics

/// 간격 토큰( space-1~8, tap-min).
public enum DSSpacing {
    public static let s1: CGFloat = 4
    public static let s2: CGFloat = 8
    public static let s3: CGFloat = 12
    public static let s4: CGFloat = 16
    /// 넓게 쓰는 카드 안쪽 여백(해보기 상세, 내 문장 카드).
    public static let s5: CGFloat = 20
    public static let s6: CGFloat = 24
    public static let s8: CGFloat = 32
    /// 누를 수 있는 모든 요소의 최소 크기(HIG 44×44pt).
    public static let tapMin: CGFloat = 44
}

/// 모서리 토큰( radius-sm·md·lg). 캡슐은 `.capsule` 모양을 쓴다.
public enum DSRadius {
    public static let sm: CGFloat = 6
    public static let md: CGFloat = 12
    public static let lg: CGFloat = 16
    /// 시트 안 큰 면(묻는 시트의 문장 판, 오늘의 문장 카드).
    public static let xl: CGFloat = 24
}

/// 선 두께 토큰. 한 그림에서만 쓰는 두께는 두지 않는다.
public enum DSStroke {
    /// 가는 테(캡슐 테두리, 점선 칸).
    public static let hairline: CGFloat = 1
    /// 보통 테(서재의 점선 책 자리).
    public static let regular: CGFloat = 1.5
}

/// 크기 토큰. 여러 곳이 같은 값을 써야 하는 크기만 둔다.
public enum DSSize {
    /// 본문 주요 버튼 높이. 애플 로그인 버튼도 같은 높이.
    public static let primaryButtonHeight: CGFloat = 50
    /// 본문 캡슐 버튼(`.dsCapsule`)의 보이는 높이. 누르는 칸은 `DSSpacing.tapMin`.
    public static let capsuleHeight: CGFloat = 34
    /// 화면 머리의 큰 아이콘(로그인 로고, 업데이트 필요, 알림 묻기).
    public static let heroIcon: CGFloat = 72
}

/// 한 장 결산(독서 끝 요약, SummaryView) 배치 값. 캔버스 시안 DA1(검은 머리 + 초록 인생문장 카드) 그대로다.
/// 이 화면에만 쓰는 값이라 간격 토큰(`DSSpacing`)과 따로 둔다.
public enum DSWrapLayout {
    /// 검은 머리 위 여백(상태 표시줄 아래부터).
    public static let heroTop: CGFloat = 8
    /// 검은 머리 아래 여백. 인생문장 카드가 이만큼 안에서 걸친다.
    public static let heroBottom: CGFloat = 52
    /// 검은 머리 줄 사이.
    public static let heroGap: CGFloat = 4
    /// 큰 숫자와 "분 읽고" 사이.
    public static let unitGap: CGFloat = 2
    /// 인생문장 카드가 검은 머리 위로 올라가는 거리.
    public static let cardOverlap: CGFloat = 36
    /// 카드 사이.
    public static let cardGap: CGFloat = 10
    /// 흰 카드 안쪽 여백.
    public static let cardPadding: CGFloat = 16
    /// 흰 카드 모서리.
    public static let cardRadius: CGFloat = 20
    /// 인생문장 카드 안쪽 여백.
    public static let lifePadding: CGFloat = 18
    /// 인생문장 카드 모서리.
    public static let lifeRadius: CGFloat = 22
    /// 인생문장 카드 안 줄 사이.
    public static let lifeGap: CGFloat = 10
    /// 인생문장 카드 그림자 번짐.
    public static let lifeShadowRadius: CGFloat = 12
    /// 인생문장 카드 그림자 내림.
    public static let lifeShadowY: CGFloat = 8
    /// 인생문장 카드 그림자 진하기.
    public static let lifeShadowOpacity: Double = 0.18
    /// 인생문장 카드가 떠오르기 전 크기.
    public static let cardStartScale: CGFloat = 0.92
    /// 인생문장이 길면 보이는 줄 수. 한 화면에 들어가게.
    public static let quoteLines = 4
    /// 울림 줄 사이.
    public static let levelGap: CGFloat = 6
    /// 울림 줄의 별 칸 폭.
    public static let starsWidth: CGFloat = 72
    /// 울림 줄의 이름 칸 폭.
    public static let levelNameWidth: CGFloat = 52
    /// 울림 막대 두께.
    public static let barHeight: CGFloat = 8
    /// 해보기 줄 위아래 여백.
    public static let actionRowPadding: CGFloat = 10
    /// 해보기 줄 동그라미 크기.
    public static let checkSize: CGFloat = 20
    /// 해보기가 많으면 보이는 줄 수. 나머지는 "해보기" 탭에서 본다.
    public static let maxActions = 3
    /// 짙은 바탕 위 흐린 글자의 불투명도.
    public static let dimOpacity: Double = 0.72
}
