import APIClient
import Foundation
import Observation

/// 문장 하나의 감상(울림, 감정, 한 줄 감상)을 고르고 저장하는 화면 상태. 문장 상세의 "내 감상" 칸이 쓰고,
/// 독서 뒤 감상 시트(SEO-208)도 같은 것을 쓴다.
///
/// 저장한 값은 `DataStore`(문장 상세의 `feeling`)에서 읽는다. 고르면 화면 값(`draft`)을 먼저 바꾸고
/// `PUT /highlights/{id}/feeling`을 세 칸 다 담아 바로 보낸다. 응답이 오면 `DataStore`가 고쳐지고, 그사이 더 바꾼 것이
/// 없으면 `draft`를 비운다. 실패하면 `draft`를 비워 마지막으로 서버가 확정한 값으로 돌아가고 오류를 알린다(ADR 0038, ADR 0039).
/// 저장이 겹치면(앞 저장의 응답 전에 또 고름) 기다리지 않고 보낸다. 늦게 온 앞 응답은 `DataStore`가 버리고,
/// 앞 저장의 실패는 뒤 저장이 결과를 정하므로 알리지 않는다.
@MainActor
@Observable
final class FeelingEditor {
    /// 화면에 보이는 감상. 울림은 늘 있다. 고르지 않았으면 첫 단계 "스쳐 감"(SEO-260).
    struct Value: Equatable {
        /// 고르지 않았을 때의 울림. 첫 단계 "스쳐 감".
        static let defaultRating = 1

        var rating: Int
        var emotions: [FeelingEmotion]
        var memo: String

        init(rating: Int = defaultRating, emotions: [FeelingEmotion] = [], memo: String = "") {
            self.rating = rating
            self.emotions = emotions
            self.memo = memo
        }

        init(_ feeling: HighlightFeeling?) {
            self.init(
                rating: feeling?.rating ?? Self.defaultRating, emotions: feeling?.emotions ?? [],
                memo: feeling?.memo ?? "")
        }
    }

    let highlightId: String
    /// 한 줄 감상 상한(코드 포인트, `GET /app-config`의 `feelingMemoMaxLength`). 받지 못했으면 nil이고 앱이 막지 않는다.
    let memoMaxLength: Int?
    /// 고를 수 있는 감정. openapi enum 순서 그대로 8개. 직접 쓰기는 없다.
    let emotionChoices: [FeelingEmotion] = FeelingEmotion.allCases

    private(set) var error: String?
    var isErrorPresented = false

    /// 화면이 먼저 바꾼 값. nil이면 `DataStore` 값을 보인다.
    private var draft: Value?
    /// 마지막으로 보낸 저장 번호.
    private var saveNumber = 0

    private let store: DataStore

    init(highlightId: String, store: DataStore, memoMaxLength: Int?) {
        self.highlightId = highlightId
        self.store = store
        self.memoMaxLength = memoMaxLength
    }

    var value: Value { draft ?? saved }

    /// 화면에 바꾼 값이 있거나 서버에 저장한 감상이 있다.
    private var hasFeeling: Bool { draft != nil || store.highlightDetail(id: highlightId)?.feeling != nil }

    /// 마지막으로 서버가 확정한 값.
    private var saved: Value { Value(store.highlightDetail(id: highlightId)?.feeling) }

    /// `"<글자 수> / <상한>"`. 상한을 받지 못했으면 nil.
    var memoCounterText: String? {
        memoMaxLength.map { "\(Self.length(value.memo)) / \($0)" }
    }

    // MARK: 동작

    /// 울림을 고른다. 저장한 감상이 있고 같은 단계면 보내지 않는다. 감상이 없으면 기본 "스쳐 감"을 눌러도 저장한다.
    func selectRating(_ rating: Int) async {
        guard value.rating != rating || !hasFeeling else { return }
        change { $0.rating = rating }
        await save()
    }

    /// 감정 칩을 켜고 끈다. 고른 순서를 지킨다.
    func toggleEmotion(_ emotion: FeelingEmotion) async {
        change { value in
            if let index = value.emotions.firstIndex(of: emotion) {
                value.emotions.remove(at: index)
            } else {
                value.emotions.append(emotion)
            }
        }
        await save()
    }

    /// 한 줄 감상 입력. 상한을 넘는 글자는 자른다. 보내지는 않는다.
    func setMemo(_ text: String) {
        let memo = Self.clamped(text, to: memoMaxLength)
        guard memo != value.memo else { return }
        change { $0.memo = memo }
    }

    /// 한 줄 감상 입력을 마칠 때(포커스가 빠질 때, 화면을 떠날 때). 저장한 값과 같으면 보내지 않는다.
    func saveMemo() async {
        guard let draft, Self.sentMemo(draft.memo) != saved.memo else { return }
        await save()
    }

    // MARK: 내부

    private func change(_ body: (inout Value) -> Void) {
        var next = value
        body(&next)
        draft = next
    }

    /// 지금 화면 값을 통째로 보낸다. 한 줄 감상이 공백뿐이면 빈 글로 보낸다.
    private func save() async {
        guard let sending = draft else { return }
        saveNumber += 1
        let number = saveNumber
        let memo = Self.sentMemo(sending.memo)
        do {
            _ = try await store.saveHighlightFeeling(
                id: highlightId, rating: sending.rating, emotions: sending.emotions, memo: memo)
        } catch {
            // 뒤에 보낸 저장이 있으면 그 결과를 따른다.
            guard number == saveNumber else { return }
            draft = nil
            self.error = ErrorText.message(for: error, failed: .save)
            isErrorPresented = true
            return
        }
        // 응답을 기다리는 사이 더 바꾼 것(쓰는 중인 한 줄 감상 등)은 남긴다.
        if draft == sending { draft = nil }
    }

    /// 보낼 한 줄 감상. 공백뿐이면 빈 글.
    static func sentMemo(_ memo: String) -> String {
        memo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : memo
    }

    /// 서버와 같이 코드 포인트로 센다.
    static func length(_ text: String) -> Int { text.unicodeScalars.count }

    /// 상한을 넘으면 넘는 글자(Character)를 뒤에서 자른다.
    static func clamped(_ text: String, to maxLength: Int?) -> String {
        guard let maxLength, length(text) > maxLength else { return text }
        var count = 0
        var result = ""
        for character in text {
            let size = character.unicodeScalars.count
            guard count + size <= maxLength else { break }
            count += size
            result.append(character)
        }
        return result
    }
}
