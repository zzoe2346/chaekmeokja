import CoreGraphics

/// 간격 토큰(`tokens.json` space-1~8, tap-min).
public enum DSSpacing {
    public static let s1: CGFloat = 4
    public static let s2: CGFloat = 8
    public static let s3: CGFloat = 12
    public static let s4: CGFloat = 16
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
