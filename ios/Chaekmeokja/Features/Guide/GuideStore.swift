import Foundation

/// 이 기기에서 사용자 가이드를 한 번이라도 띄웠는지.
/// 첫 독서 팁(`FirstPhotoStore`)처럼 기기에만 둔다. 로그아웃과 계정 지우기에 지우지 않고, 다시 깔면 처음부터 다시 뜬다.
struct GuideStore {
    private static let key = "hasSeenGuide"

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    var hasSeenGuide: Bool {
        defaults.bool(forKey: Self.key)
    }

    func markSeen() {
        defaults.set(true, forKey: Self.key)
    }
}
