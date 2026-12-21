package com.chaekmeokja.photo.domain;

import jakarta.persistence.LockModeType;
import java.util.Collection;
import java.util.List;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

/**
 * 찾는 메서드는 모두 사용자 ID를 함께 받는다. 남의 사진은 없는 사진과 같다(404).
 */
public interface PageImageRepository extends JpaRepository<PageImage, Long> {

    Optional<PageImage> findByPublicIdAndUserId(String publicId, Long userId);

    /** 행을 잠그고 읽는다. 같은 사진의 완료 통보·다시 찍기가 줄을 선다. 트랜잭션 안에서 부른다 */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select p from PageImage p where p.publicId = :publicId and p.userId = :userId")
    Optional<PageImage> findOwnedForUpdate(String publicId, Long userId);

    /** 같은 사용자의 같은 {@code Idempotency-Key}로 등록한 사진(유일 인덱스 {@code ux_page_images_user_key}) */
    Optional<PageImage> findByUserIdAndIdempotencyKey(Long userId, String idempotencyKey);

    /** 그 세션의 사진 중 그 상태가 아닌 것({@code replaced}를 넘긴다), {@code shotOrder} 순 */
    List<PageImage> findBySessionIdAndStatusNotOrderByShotOrderAsc(Long sessionId, PhotoStatus status);

    /** 그 세션들의 사진 중 그 상태가 아닌 것({@code replaced}를 넘긴다) */
    List<PageImage> findBySessionIdInAndStatusNot(Collection<Long> sessionIds, PhotoStatus status);

    /** 그 세션들의 사진 전부(다시 찍기로 바뀐 것도). 세션 지우기에서 쓴다 */
    List<PageImage> findAllBySessionIdIn(Collection<Long> sessionIds);

    /**
     * 추천 상태가 {@code none}이면 {@code pending}으로(AI 추천 받기). 1이면 바꿈, 0이면 이미 받았거나 받는 중. 동시에 두 번 와도 행
     * 잠금 뒤 조건을 다시 보아 하나만 1이다
     */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(
            value =
                    "UPDATE page_images SET rank_status = 'pending', updated_at = :now WHERE id = :id AND rank_status = 'none'",
            nativeQuery = true)
    int markRankPending(long id, java.time.Instant now);

    /**
     * 분석이 끝난 사진({@code ready}, 추천 {@code done})을 넣는다(온보딩 예시). 저장소 키는 {@link PageImage#storageKeyOf}로 부르는 쪽이
     * 넘긴다. 같은 사용자의 같은 키가 있으면 유일 인덱스 {@code ux_page_images_user_key}에 걸려 실패한다
     */
    @Modifying
    @Query(value = """
			INSERT INTO page_images (public_id, user_id, session_id, shot_order, status, storage_key, content_type, byte_size,
			                         idempotency_key, request_hash, uploaded_at, rank_status, created_at, updated_at)
			VALUES (:publicId, :userId, :sessionId, :shotOrder, 'ready', :storageKey, :contentType, :byteSize,
			        :idempotencyKey, :idempotencyKey, :now, 'done', :now, :now)
			""", nativeQuery = true)
    int insertReady(
            String publicId,
            long userId,
            long sessionId,
            int shotOrder,
            String storageKey,
            String contentType,
            long byteSize,
            String idempotencyKey,
            java.time.Instant now);

    Optional<PageImage> findByPublicId(String publicId);

    /** 그 사진의 추천 상태 */
    @Query(value = "SELECT rank_status FROM page_images WHERE id = :id", nativeQuery = true)
    String rankStatus(long id);

    /** 그 세션들의 사진을 한 문장으로 지운다(자기 참조 {@code replaced_by}도 함께) */
    @Modifying(flushAutomatically = true)
    @Query("delete from PageImage p where p.sessionId in :sessionIds")
    int deleteAllBySessions(Collection<Long> sessionIds);
}
