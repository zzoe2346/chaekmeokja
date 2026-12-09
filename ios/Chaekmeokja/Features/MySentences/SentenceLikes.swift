import Foundation
import Observation

/// 문장마다 누른 하트(좋아요) 수. 울림과 따로, 몇 번이든 누른다.
/// 서버에 보내지 않고 기기에만 둔다(문장 탭 기획 2번 A안). 앱을 지우거나 폰을 바꾸면 0부터다.
@MainActor
@Observable
final class SentenceLikes {
    static let shared = SentenceLikes(defaults: .standard)
    static let key = "mySentences.likes"

    private(set) var counts: [String: Int]
    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        counts = (defaults.dictionary(forKey: Self.key) as? [String: Int]) ?? [:]
    }

    func count(_ id: String) -> Int { counts[id] ?? 0 }

    func like(_ id: String) {
        counts[id, default: 0] += 1
        defaults.set(counts, forKey: Self.key)
    }
}
