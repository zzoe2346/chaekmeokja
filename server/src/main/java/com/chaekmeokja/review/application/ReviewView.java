package com.chaekmeokja.review.application;

import com.fasterxml.jackson.annotation.JsonInclude;
import java.util.List;
import org.jspecify.annotations.Nullable;

/**
 * 되짚어 보기 조회의 모양.
 *
 * @param pollAfterMs {@code queued}·{@code processing} 사진이나 AI 추천을 고르는 중({@code recommendation: pending})인 사진이 있을
 * 때만, 없으면 {@code null}
 */
public record ReviewView(
        String sessionId,
        String status,
        Progress progress,
        @Nullable Integer pollAfterMs,
        List<Photo> photos) {

    /** @param ready 분석이 끝난({@code ready}·{@code low_ocr}·{@code failed}) 사진 수 */
    public record Progress(int total, int ready) {}

    /**
     * @param pageNumber 없으면 {@code null}
     * @param draft 저장한 선택, 없으면 {@code null}
     * @param recommendation AI 추천({@link Recommendation}의 값). {@code done}일 때만 {@code recommended}가 찬다. 늘 보내지만 이 칸이
     * 없던 앱과 가짜 본문이 깨지지 않게 필수로 두지 않는다
     */
    public record Photo(
            String photoId,
            int shotOrder,
            @Nullable Integer pageNumber,
            String status,
            int sentenceCount,
            int otherSentenceCount,
            List<Marked> marked,
            List<Recommended> recommended,
            @Nullable DraftView draft,

            @JsonInclude(JsonInclude.Include.NON_NULL) @Nullable
            String recommendation) {}

    /** AI 추천 상태의 값 */
    public static final class Recommendation {

        /** 아직 받지 않음. 앱이 "AI 추천 받기" 버튼을 보인다 */
        public static final String NONE = "none";

        /** 고르는 중. 앱이 다시 부른다({@code pollAfterMs}) */
        public static final String PENDING = "pending";

        /** 끝. {@code recommended}가 비었으면 추천할 문장을 찾지 못한 것 */
        public static final String DONE = "done";

        /** 받을 수 없는 사진({@code ready}가 아니거나 문장이 없음). 버튼을 보이지 않는다 */
        public static final String UNAVAILABLE = "unavailable";

        private Recommendation() {}
    }

    public record Marked(int start, int end, String text, String markType) {}

    public record Recommended(int start, int end, String text) {}
}
