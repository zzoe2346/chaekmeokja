package com.chaekmeokja.user.domain;

import java.time.Instant;
import java.util.List;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

public interface DeviceRepository extends JpaRepository<Device, String> {

    /**
     * 기기를 이 계정에 등록하거나 덮어쓴다. 다른 계정에 있던 기기면 이 계정으로 옮긴다.
     * 한 문장(INSERT … ON CONFLICT)이라 같은 기기의 등록이 동시에 와도 행은 하나이고, 진 쪽도 실패하지 않고 덮어쓴다.
     */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(value = """
			insert into devices (id, user_id, platform, push_token, app_version, created_at, updated_at)
			values (:id, :userId, :platform, :pushToken, :appVersion, :now, :now)
			on conflict (id) do update set user_id = excluded.user_id, platform = excluded.platform,
				push_token = excluded.push_token, app_version = excluded.app_version, updated_at = excluded.updated_at
			""", nativeQuery = true)
    void upsert(String id, long userId, String platform, String pushToken, String appVersion, Instant now);

    /** 그 계정의 기기(복습 푸시) */
    List<Device> findByUserId(Long userId);

    /** 계정 삭제 때 그 계정의 기기를 모두 지운다 */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query("delete from Device d where d.userId = :userId")
    int deleteAllOwned(long userId);

    /** 토큰이 그대로일 때만 지운다(무효 토큰 정리, 그 사이 다시 등록된 기기는 남긴다) */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query("delete from Device d where d.id = :id and d.pushToken = :pushToken")
    int deleteWithToken(String id, String pushToken);

    /** 이 계정의 기기일 때만 지운다. 다른 계정의 기기면 0 */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query("delete from Device d where d.id = :id and d.userId = :userId")
    int deleteOwned(String id, long userId);
}
