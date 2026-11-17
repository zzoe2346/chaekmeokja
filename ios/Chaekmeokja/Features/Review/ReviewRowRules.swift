import APIClient

/// 되짚어 보기 줄 사이 칸의 규칙. 뷰는 칸을 늘 두고 이 값으로 높이와 동작만 바꾼다(`design-system.md` "움직임").

/// 바로 붙은 두 고른 줄 사이 "묶기" 칸을 보일지.
enum ReviewJoin {
    /// 바로 붙은 두 줄이 둘 다 골라져 있을 때만 보인다.
    static func shows(left: ReviewRange, leftSelected: Bool, right: ReviewRange, rightSelected: Bool) -> Bool {
        leftSelected && rightSelected && left.end + 1 == right.start
    }
}

/// 묶음 문장 사이 칸을 눌렀을 때 할 일.
enum ReviewCutTap {
    enum Action: Equatable {
        /// 그 자리에서 나눈다.
        case cut
        /// 묶음을 고른다. 묶음의 다른 곳을 누른 것과 같다.
        case toggle
    }

    /// 고른 묶음은 나누고, 고르지 않은 묶음은 고른다.
    static func action(isSelected: Bool) -> Action {
        isSelected ? .cut : .toggle
    }
}
