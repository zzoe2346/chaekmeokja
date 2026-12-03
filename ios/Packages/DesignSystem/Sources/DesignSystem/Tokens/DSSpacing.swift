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

/// 결산 장(독서 끝 요약, SummaryView) 배치 값. 시제품(`FlowPrototypeView` WrapStage) 그대로다.
/// 이 장에만 쓰는 값이라 간격 토큰(`DSSpacing`)과 따로 둔다.
public enum DSWrapLayout {
    /// 장 맨 위(상태 표시줄 칸 포함)에서 내용까지.
    public static let pageTop: CGFloat = 60
    /// 첫 장(읽은 시간) 내용 위 여백.
    public static let timeTop: CGFloat = 70
    /// 나머지 장 내용 위 여백.
    public static let contentTop: CGFloat = 50
    /// 장 내용 아래 여백. 아래 안내와 "마치기" 캡슐에 가리지 않게.
    public static let contentBottom: CGFloat = 150
    /// 첫 장 줄 사이.
    public static let timeGap: CGFloat = 8
    /// 큰 숫자와 "분" 사이.
    public static let unitGap: CGFloat = 2
    /// 큰 숫자 아래 줄 위 여백.
    public static let leadTop: CGFloat = 14
    /// 울림·인생문장 장 줄 사이.
    public static let sectionGap: CGFloat = 18
    /// 해보기 장 줄 사이, 인생문장 카드 안 줄 사이, 아래 안내와 캡슐 사이.
    public static let itemGap: CGFloat = 14
    /// 울림 막대 사이.
    public static let barGap: CGFloat = 10
    /// 막대와 숫자·이름 사이.
    public static let barLabelGap: CGFloat = 8
    /// 0개 막대도 보이는 높이.
    public static let barMin: CGFloat = 24
    /// 가장 많은 막대가 더 자라는 높이.
    public static let barRange: CGFloat = 200
    /// 막대 칸 전체 높이(숫자·이름 포함). 글자가 커지면 더 늘어난다.
    public static let barChart: CGFloat = 300
    /// 막대 모서리.
    public static let barRadius: CGFloat = 10
    /// 인생문장 카드 안쪽 여백.
    public static let cardPadding: CGFloat = 26
    /// 인생문장 카드 모서리.
    public static let cardRadius: CGFloat = 24
    /// 인생문장 카드 테 두께.
    public static let cardLine: CGFloat = 2
    /// 인생문장 카드 그림자 번짐.
    public static let cardShadowRadius: CGFloat = 30
    /// 인생문장 카드 그림자 내림.
    public static let cardShadowY: CGFloat = 20
    /// 인생문장 카드가 떠오르기 전 크기.
    public static let cardStartScale: CGFloat = 0.5
    /// 해보기 카드 안쪽 여백.
    public static let actionPadding: CGFloat = 20
    /// 해보기 카드 모서리.
    public static let actionRadius: CGFloat = 20
    /// 해보기 카드가 떠오르기 전 내려간 거리.
    public static let actionStartOffset: CGFloat = 30
    /// 위 진행 막대 두께.
    public static let progressHeight: CGFloat = 3
    /// 위 진행 막대 칸 사이.
    public static let progressGap: CGFloat = 4
    /// 위 진행 막대 위 여백(상태 표시줄 아래).
    public static let progressTop: CGFloat = 8
    /// 지나지 않은 진행 칸의 불투명도.
    public static let progressDim: Double = 0.25
    /// 아래 안내 글자의 불투명도.
    public static let hintOpacity: Double = 0.75
    /// 큰 숫자 아래 줄과 막대 이름의 불투명도.
    public static let leadOpacity: Double = 0.85
    /// 해보기 장 아래 안내의 불투명도.
    public static let noteOpacity: Double = 0.9
    /// 안내 화살표와 글 사이.
    public static let hintGap: CGFloat = 2
    /// 안내가 들썩이는 거리.
    public static let hintBob: CGFloat = 6
    /// "마치기" 캡슐 높이.
    public static let finishHeight: CGFloat = 54
    /// "마치기" 캡슐 아래 여백.
    public static let finishBottom: CGFloat = 12
    /// 장 안이 화면보다 길 때, 다음 장으로 넘어가려면 장 끝을 지나 더 끌어야 하는 거리(화면 높이 비율).
    public static let pageAdvanceRatio: CGFloat = 0.15
}
