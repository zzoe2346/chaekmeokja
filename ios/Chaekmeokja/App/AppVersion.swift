/// `1.2.0` 같은 점 버전 비교.
enum AppVersion {
    /// `version`이 `minimum`보다 낮으면 true.
    ///
    /// 점으로 나눠 숫자로 앞에서부터 비교하고 빈 자리는 0으로 본다(`1.2` = `1.2.0`).
    /// 어느 쪽이든 숫자로 못 읽으면 막지 않는다(false).
    static func isBelow(_ version: String, minimum: String) -> Bool {
        guard let current = parts(version), let required = parts(minimum) else {
            return false
        }
        let count = max(current.count, required.count)
        for index in 0..<count {
            let left = index < current.count ? current[index] : 0
            let right = index < required.count ? required[index] : 0
            if left != right {
                return left < right
            }
        }
        return false
    }

    private static func parts(_ text: String) -> [Int]? {
        let pieces = text.split(separator: ".", omittingEmptySubsequences: false)
        guard !pieces.isEmpty else { return nil }
        var numbers: [Int] = []
        for piece in pieces {
            guard !piece.isEmpty, piece.allSatisfy(\.isASCII), let number = Int(piece), number >= 0 else {
                return nil
            }
            numbers.append(number)
        }
        return numbers
    }
}
