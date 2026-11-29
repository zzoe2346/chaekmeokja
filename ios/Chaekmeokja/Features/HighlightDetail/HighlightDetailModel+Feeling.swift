import APIClient
import Foundation

/// 문장 상세의 "내 감상" 칸(SEO-207). 값과 저장은 `FeelingEditor`가 갖고, 여기서는 화면 모델 이름으로 내보낸다.
extension HighlightDetailModel {
    /// 화면에 보이는 울림(1~5). 고르지 않았으면 nil. 기본값은 없다.
    var feelingRating: Int? { feelingEditor.value.rating }
    /// 고른 감정, 고른 순서.
    var feelingEmotions: [FeelingEmotion] { feelingEditor.value.emotions }
    var feelingMemo: String { feelingEditor.value.memo }
    /// 감정 칩. 정해진 8개뿐이고 직접 쓰기는 없다.
    var feelingEmotionChoices: [FeelingEmotion] { feelingEditor.emotionChoices }
    /// 한 줄 감상 `"<글자 수> / <상한>"`. 상한을 받지 못했으면 nil.
    var feelingMemoCounterText: String? { feelingEditor.memoCounterText }
    var feelingError: String? { feelingEditor.error }
    var isFeelingErrorPresented: Bool {
        get { feelingEditor.isErrorPresented }
        set { feelingEditor.isErrorPresented = newValue }
    }

    func selectRating(_ rating: Int) async {
        await feelingEditor.selectRating(rating)
    }

    func toggleEmotion(_ emotion: FeelingEmotion) async {
        await feelingEditor.toggleEmotion(emotion)
    }

    func setFeelingMemo(_ text: String) {
        feelingEditor.setMemo(text)
    }

    func saveFeelingMemo() async {
        await feelingEditor.saveMemo()
    }
}
