import CoreGraphics

/// 간격 토큰(`tokens.json` space-1~8, tap-min).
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

/// 모서리 토큰(`tokens.json` radius-sm·md·lg). 캡슐은 `.capsule` 모양을 쓴다.
public enum DSRadius {
    public static let sm: CGFloat = 6
    public static let md: CGFloat = 12
    public static let lg: CGFloat = 16
}

/// 크기 토큰. 여러 곳이 같은 값을 써야 하는 크기만 둔다.
public enum DSSize {
    /// 본문 주요 버튼 높이(`design-system.md` "Button"). 애플 로그인 버튼도 같은 높이.
    public static let primaryButtonHeight: CGFloat = 50
}
