import Foundation

/// 온보딩과 처음 한 번 띄우는 안내(코치마크)를 기기에 적어 둔다.
/// 기기에만 둔다. 다시 깔면 처음부터 다시 뜬다.
struct OnboardingStore {
    /// 처음 한 번 띄우는 안내.
    enum Mark: String, CaseIterable {
        /// 되짚어 보기 5단계(예시 책에서만).
        case review
        /// 홈 첫 방문: 스캔 버튼.
        case scan
        /// 서재 첫 방문: 책, 책 더하기.
        case shelf
        /// 문장 탭 첫 방문: 넘기기, 모아 보기.
        case shorts
        /// 책 고르기 시트 첫 방문(읽는 책이 예시 책뿐일 때): 책 더하기 버튼.
        case bookAdd
        /// 첫 실제 찍기: 셔터 위 "밑줄 없어도 돼요" 한 줄. 한 장 찍으면 다시 띄우지 않는다.
        case capturePick
    }

    private static let markPrefix = "coachMark."
    private static let sampleBookKey = "onboarding.sampleBookId"
    private static let guestKey = "onboarding.isGuest"
    private static let sampleSessionKey = "onboarding.sampleSessionId"
    private static let sampleUserKey = "onboarding.sampleUserId"

    private static let tryCardDismissedKey = "onboarding.tryCardDismissed"

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    func hasSeen(_ mark: Mark) -> Bool {
        defaults.bool(forKey: Self.markPrefix + mark.rawValue)
    }

    func markSeen(_ mark: Mark) {
        defaults.set(true, forKey: Self.markPrefix + mark.rawValue)
    }

    /// 설정 > 도움말 "안내 다시 보기"와 개발 도구. 모든 안내가 다시 처음 한 번 뜬다.
    func resetMarks() {
        for mark in Mark.allCases {
            defaults.removeObject(forKey: Self.markPrefix + mark.rawValue)
        }
    }

    /// 온보딩에서 만든 예시 책(bk_…). 홈 히어로가 "예시 책"으로 보인다.
    var sampleBookId: String? {
        get { defaults.string(forKey: Self.sampleBookKey) }
        nonmutating set { defaults.set(newValue, forKey: Self.sampleBookKey) }
    }

    /// 예시 책 되짚어 보기 세션(ss_…). 이 세션은 체험이라 마치면 고른 것과 상관없이 쪽의 문장을 모두 남긴다.
    var sampleSessionId: String? {
        get { defaults.string(forKey: Self.sampleSessionKey) }
        nonmutating set { defaults.set(newValue, forKey: Self.sampleSessionKey) }
    }

    /// Apple로 바로 가입한 새 계정의 ID. 그 계정은 게스트가 아니어도 앱을 다시 열면 체험으로 돌아간다.
    var sampleUserId: String? {
        get { defaults.string(forKey: Self.sampleUserKey) }
        nonmutating set { defaults.set(newValue, forKey: Self.sampleUserKey) }
    }

    /// 마지막으로 들어간 계정이 게스트인지. 연결이 없을 때 약관 동의 전 게스트도 서재로 보내려고 적어 둔다.
    var isGuest: Bool {
        get { defaults.bool(forKey: Self.guestKey) }
        nonmutating set { defaults.set(newValue, forKey: Self.guestKey) }
    }

    /// 홈의 체험 카드를 ✕로 닫았는지.
    var tryCardDismissed: Bool {
        get { defaults.bool(forKey: Self.tryCardDismissedKey) }
        nonmutating set { defaults.set(newValue, forKey: Self.tryCardDismissedKey) }
    }

    /// 개발 도구 "온보딩 처음부터": 이 파일이 적은 값을 모두 지운다.
    func resetAll() {
        resetMarks()
        defaults.removeObject(forKey: Self.sampleBookKey)
        defaults.removeObject(forKey: Self.sampleSessionKey)
        defaults.removeObject(forKey: Self.sampleUserKey)
        defaults.removeObject(forKey: Self.tryCardDismissedKey)
    }
}
