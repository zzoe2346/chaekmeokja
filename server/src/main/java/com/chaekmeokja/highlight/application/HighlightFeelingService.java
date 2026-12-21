package com.chaekmeokja.highlight.application;

import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.highlight.domain.Highlight;
import com.chaekmeokja.highlight.domain.HighlightFeelings;
import com.chaekmeokja.highlight.domain.HighlightRepository;
import java.time.Clock;
import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.jspecify.annotations.Nullable;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 문장 감상 저장. 문장 하나에 감상 하나를 통째로 덮어쓴다. 세 칸이 모두 비면 지운다.
 * <p>
 * {@code memo}는 문장 본문과 같은 급이라 로그·이벤트·에러 안내에 싣지 않는다.
 */
@Service
public class HighlightFeelingService {

    private static final int RATING_MIN = 1;

    private static final int RATING_MAX = 5;

    private final HighlightQueryService queries;

    private final HighlightRepository highlights;

    private final HighlightFeelings feelings;

    private final PolicyProperties policies;

    private final Clock clock;

    HighlightFeelingService(
            HighlightQueryService queries,
            HighlightRepository highlights,
            HighlightFeelings feelings,
            PolicyProperties policies,
            Clock clock) {
        this.queries = queries;
        this.highlights = highlights;
        this.feelings = feelings;
        this.policies = policies;
        this.clock = clock;
    }

    /**
     * 감상을 저장하고 문장 상세를 돌려준다. 빠진 칸은 빈 값으로 친다.
     *
     * @throws BusinessException 남의 것·없는 것·dismissed·지운 것은 404, 칸 값이 틀리면 422 VALIDATION_FAILED
     */
    @Transactional
    public HighlightDetail save(
            String userPublicId,
            String highlightPublicId,
            @Nullable Integer rating,
            @Nullable List<String> emotions,
            @Nullable String memo) {
        long userId = queries.userId(userPublicId);
        // 잠가 읽는다. 문장 지우기(deleted_at)와 겹치면 지운 뒤에는 404가 되어, 지운 문장에 감상 행이 새로 생기지 않는다
        Highlight h = highlights
                .findTargetForUpdate(highlightPublicId, userId)
                .orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
        Integer checkedRating = checkedRating(rating);
        List<String> keys = checkedEmotions(emotions);
        String checkedMemo = checkedMemo(memo);
        if (checkedRating == null && keys.isEmpty() && checkedMemo.isEmpty()) {
            feelings.delete(h.id());
        } else {
            feelings.upsert(h.id(), userId, checkedRating, keys, checkedMemo, clock.instant());
        }
        return queries.detail(userId, h);
    }

    private static @Nullable Integer checkedRating(@Nullable Integer rating) {
        if (rating != null && (rating < RATING_MIN || rating > RATING_MAX)) {
            throw invalid("rating", "울림은 " + RATING_MIN + "부터 " + RATING_MAX + "까지 고를 수 있어요");
        }
        return rating;
    }

    /** 정해진 키만 받는다. 같은 키는 하나로, 처음 나온 순서대로 */
    private static List<String> checkedEmotions(@Nullable List<String> emotions) {
        if (emotions == null) {
            return List.of();
        }
        Set<String> keys = new LinkedHashSet<>();
        for (String key : emotions) {
            if (key == null || FeelingEmotion.of(key).isEmpty()) {
                throw invalid("emotions", "고를 수 있는 감정이 아니에요");
            }
            keys.add(key);
        }
        return new ArrayList<>(keys);
    }

    private String checkedMemo(@Nullable String memo) {
        if (memo == null) {
            return "";
        }
        // PostgreSQL text는 NUL을 받지 않는다. 저장에서 500이 나지 않게 먼저 막는다
        if (memo.indexOf(0) >= 0) {
            throw invalid("memo", "한 줄 감상에 쓸 수 없는 글자가 있어요");
        }
        int max = policies.feelingMemoMaxLength();
        if (memo.codePointCount(0, memo.length()) > max) {
            throw invalid("memo", "한 줄 감상은 " + max + "자까지예요");
        }
        return memo;
    }

    private static BusinessException invalid(String field, String message) {
        return new BusinessException(ErrorCode.VALIDATION_FAILED, Map.of("fields", Map.of(field, message)));
    }
}
