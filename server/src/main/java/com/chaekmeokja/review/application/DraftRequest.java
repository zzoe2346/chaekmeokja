package com.chaekmeokja.review.application;

import com.chaekmeokja.review.domain.SentenceRange;
import java.util.List;

/**
 * 모양을 검사한 임시 저장 요청. 범위가 문장 안인지는 사진의 문장표로 따로 본다.
 *
 * @param pageNumberPresent 본문에 {@code pageNumber} 키가 있었는지(없으면 쪽수를 그대로 둔다)
 * @param pageNumber 키가 있을 때 값, {@code null}이면 지운다
 */
record DraftRequest(
        List<SentenceRange> selections,
        List<String> manualTexts,
        boolean skipped,
        boolean pageNumberPresent,
        Integer pageNumber) {}
