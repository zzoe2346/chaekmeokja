/// 두 글의 바뀐 곳. 글자(Character) 배열의 가장 긴 공통 부분열로 맞춘다.
///
/// 맞는 글자 사이에서 바뀐 한 덩어리(지움, 더함, 둘 다)가 "1곳"이다.
enum TextDiff {
    enum Kind: Equatable, Sendable {
        case same
        case removed
        case added
    }

    struct Segment: Equatable, Sendable {
        let kind: Kind
        let text: String
    }

    struct Result: Equatable, Sendable {
        /// 지금 글. `same`과 `removed`만.
        let old: [Segment]
        /// 고친 글. `same`과 `added`만.
        let new: [Segment]
        let changeCount: Int
    }

    private enum Step {
        case same(Character)
        case removed(Character)
        case added(Character)
    }

    static func compare(_ old: String, _ new: String) -> Result {
        let steps = steps(Array(old), Array(new))
        var oldSegments: [Segment] = []
        var newSegments: [Segment] = []
        var changeCount = 0
        var inChange = false
        for step in steps {
            switch step {
            case .same(let character):
                append(character, .same, to: &oldSegments)
                append(character, .same, to: &newSegments)
                inChange = false
            case .removed(let character):
                append(character, .removed, to: &oldSegments)
                if !inChange { changeCount += 1 }
                inChange = true
            case .added(let character):
                append(character, .added, to: &newSegments)
                if !inChange { changeCount += 1 }
                inChange = true
            }
        }
        return Result(old: oldSegments, new: newSegments, changeCount: changeCount)
    }

    /// 이웃한 같은 종류의 글자는 한 조각으로 합친다.
    private static func append(_ character: Character, _ kind: Kind, to segments: inout [Segment]) {
        if let last = segments.last, last.kind == kind {
            segments[segments.count - 1] = Segment(kind: kind, text: last.text + String(character))
        } else {
            segments.append(Segment(kind: kind, text: String(character)))
        }
    }

    private static func steps(_ a: [Character], _ b: [Character]) -> [Step] {
        // lengths[i][j]: a[i...]와 b[j...]의 가장 긴 공통 부분열 길이.
        var lengths = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in stride(from: a.count - 1, through: 0, by: -1) {
            for j in stride(from: b.count - 1, through: 0, by: -1) {
                lengths[i][j] = a[i] == b[j] ? lengths[i + 1][j + 1] + 1 : max(lengths[i + 1][j], lengths[i][j + 1])
            }
        }
        var steps: [Step] = []
        var i = 0
        var j = 0
        while i < a.count, j < b.count {
            if a[i] == b[j] {
                steps.append(.same(a[i]))
                i += 1
                j += 1
            } else if lengths[i + 1][j] >= lengths[i][j + 1] {
                steps.append(.removed(a[i]))
                i += 1
            } else {
                steps.append(.added(b[j]))
                j += 1
            }
        }
        steps += a[i...].map { .removed($0) }
        steps += b[j...].map { .added($0) }
        return steps
    }
}
