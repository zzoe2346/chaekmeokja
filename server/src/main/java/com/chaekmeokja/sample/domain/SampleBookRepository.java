package com.chaekmeokja.sample.domain;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

public interface SampleBookRepository extends JpaRepository<SampleBook, Long> {

    /** 그 사용자의 행을 지운다(책이 지워져 다시 만들 때, 계정 완전 삭제 때). 지웠으면 1 */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(value = "DELETE FROM sample_books WHERE user_id = :userId", nativeQuery = true)
    int deleteOfUser(long userId);
}
