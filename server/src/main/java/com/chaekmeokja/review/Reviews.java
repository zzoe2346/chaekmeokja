package com.chaekmeokja.review;

import java.util.Collection;
import java.util.List;
import java.util.Map;

/**
 * 다른 모듈이 되짚어 보기를 읽는 공개 인터페이스. library가 서재 홈의 정리할 독서({@code pending})를 만든다(REV-13).
 */
public interface Reviews {

    /** 세션 내부 ID별, 임시 저장이 있는 살아 있는 사진 수. 하나도 없는 세션은 빠진다 */
    Map<Long, Integer> draftedPhotoCounts(Collection<Long> sessionIds);

    /** 사진 한 장의 페이지 문장을 넣는다(온보딩 예시, 워커 대신). 부른 쪽 트랜잭션에 묶인다 */
    void addSentences(long imageId, List<NewPageSentence> sentences);
}
