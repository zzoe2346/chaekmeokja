package com.chaekmeokja.photo.domain;

import java.util.List;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

public interface StorageDeletionRepository extends JpaRepository<StorageDeletion, Long> {

    /**
     * 덜 실패한 것, 오래된 것부터 최대 {@code limit}줄을 잠가 집는다. 계속 실패하는 줄이 앞을 막지 않게 시도 횟수로 먼저 줄 세운다.
     * 다른 서버가 잡은 줄은 건너뛴다({@code SKIP LOCKED})
     */
    @Query(
            value = "SELECT * FROM storage_deletions ORDER BY attempts, id LIMIT :limit FOR UPDATE SKIP LOCKED",
            nativeQuery = true)
    List<StorageDeletion> lockBatch(int limit);
}
