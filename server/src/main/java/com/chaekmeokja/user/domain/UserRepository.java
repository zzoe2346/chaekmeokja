package com.chaekmeokja.user.domain;

import java.util.List;
import java.util.Optional;

import jakarta.persistence.LockModeType;

import org.springframework.data.domain.Limit;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;

/**
 * 찾는 메서드는 모두 지운 계정({@code deleted_at}이 찍힌 계정)을 빼고 찾는다(SET-05).
 */
public interface UserRepository extends JpaRepository<User, Long> {

	@Query("select u from User u where u.publicId = :publicId and u.deletedAt is null")
	Optional<User> findActiveByPublicId(String publicId);

	@Query("select u from User u where u.id = :id and u.deletedAt is null")
	Optional<User> findActiveById(Long id);

	/** 살아 있는 계정을 내부 ID 순으로, {@code afterId} 뒤부터(복습 예약 작업) */
	@Query("select u from User u where u.id > :afterId and u.deletedAt is null order by u.id")
	List<User> findActiveAfter(long afterId, Limit limit);

	@Query("select count(u) > 0 from User u where u.publicId = :publicId and u.deletedAt is null")
	boolean existsActiveByPublicId(String publicId);

	/**
	 * 행을 잠그고({@code SELECT … FOR UPDATE}) 읽는다. 같은 계정을 고치는 요청(설정 변경, 계정 삭제)이 줄을 서서, 서로 다른 칸을
	 * 바꾼 동시 요청이 서로의 쓰기를 덮지 않는다(엔티티는 모든 칸을 한꺼번에 UPDATE한다). 트랜잭션 안에서 부른다.
	 */
	@Lock(LockModeType.PESSIMISTIC_WRITE)
	@Query("select u from User u where u.publicId = :publicId and u.deletedAt is null")
	Optional<User> findActiveByPublicIdForUpdate(String publicId);

}
