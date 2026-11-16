import Foundation

/// 이 기기에서 사진을 한 장이라도 업로드 큐에 넣었는지(SES-02 첫 독서 팁).
/// 기기에만 둔다. 로그아웃과 계정 지우기에 지우지 않고, 다시 깔면 처음부터 다시 보인다.
struct FirstPhotoStore {
    private static let key = "hasTakenFirstPhoto"

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    var hasTakenFirstPhoto: Bool {
        defaults.bool(forKey: Self.key)
    }

    func markFirstPhoto() {
        defaults.set(true, forKey: Self.key)
    }
}
