package com.chaekmeokja.photo;

import java.util.Collection;
import java.util.List;
import java.util.Optional;

/**
 * 다른 모듈이 사진을 읽는 공개 인터페이스. review가 되짚어 보기에서 세션의 사진을 읽는다.
 */
public interface Photos {

    /**
     * 서버가 가진 파일을 새 사진 키로 저장소에 올린다(온보딩 예시). 저장소를 부르므로 DB 트랜잭션 밖에서 부른다. 사진 행은
     * {@link #addStaged}로 넣고, 그 트랜잭션이 실패하면 {@link #discard}로 지울 목록에 남긴다.
     */
    StagedPhoto stage(byte[] content, String contentType);

    /**
     * 올린 파일로 분석이 끝난 사진 행을 넣는다(온보딩 예시): {@code ready}, 추천 {@code done}, {@code uploaded_at = 지금}. 분석 작업은 넣지
     * 않는다. 부른 쪽 트랜잭션에 묶인다. 세션의 사진 수는 부른 쪽이 맞춘다.
     *
     * @param idempotencyKey 사진 행의 키(같은 사용자에 하나). 같은 키의 사진이 이미 있으면 유일 키 위반으로 실패한다
     */
    PhotoRef addStaged(long userId, long sessionId, int shotOrder, StagedPhoto staged, String idempotencyKey);

    /** 사진 행을 넣지 못한 파일을 지울 목록({@code storage_deletions})에 넣는다. 자기 트랜잭션에서 커밋한다 */
    void discard(StagedPhoto staged);

    /** 내부 ID의 공개 ID(ph_…). 없으면 빈 값 */
    Optional<String> publicIdOf(long imageId);

    /** 그 세션의 살아 있는(다시 찍기로 바뀌지 않은) 사진을 {@code shotOrder} 순으로 */
    List<PhotoRef> forSession(long sessionId);

    /** 그 세션들의 살아 있는 사진 */
    List<PhotoRef> forSessions(Collection<Long> sessionIds);

    /** 그 사용자의 사진(ph_…). 없거나 남의 사진이면 빈 값. 다시 찍기로 바뀐 사진도 준다({@code status: replaced}) */
    Optional<PhotoRef> find(long userId, String photoPublicId);

    /**
     * 쪽수를 고치거나({@code null}이면) 지운다(CAP-06). 부른 쪽 트랜잭션에서 사진 행을 바꾼다. 범위 검사는 부른 쪽이 한다(1~9999).
     *
     * @throws com.chaekmeokja.common.error.BusinessException 없거나 남의 사진이면 404 NOT_FOUND
     */
    void changePageNumber(long userId, String photoPublicId, Integer pageNumber);

    /**
     * AI 추천 받기. 추천 상태가 {@code none}이면 {@code pending}으로 바꾸고 {@code rank_photo} 작업을 넣는다(부른 쪽 트랜잭션). 이미
     * {@code pending}·{@code done}이면 아무것도 하지 않는다. 사진 상태 검사는 부른 쪽이 한다.
     *
     * @param imageId 사진의 내부 ID({@link PhotoRef#id()})
     * @return 지금 추천 상태({@code pending}·{@code done})
     */
    String requestRecommendation(long imageId);
}
