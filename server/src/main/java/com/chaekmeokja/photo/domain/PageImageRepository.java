package com.chaekmeokja.photo.domain;

import java.util.Optional;

import org.springframework.data.jpa.repository.JpaRepository;

/**
 * 찾는 메서드는 모두 사용자 ID를 함께 받는다. 남의 사진은 없는 사진과 같다(404).
 */
public interface PageImageRepository extends JpaRepository<PageImage, Long> {

	Optional<PageImage> findByPublicIdAndUserId(String publicId, Long userId);

	/** 같은 사용자의 같은 {@code Idempotency-Key}로 등록한 사진(유일 인덱스 {@code ux_page_images_user_key}) */
	Optional<PageImage> findByUserIdAndIdempotencyKey(Long userId, String idempotencyKey);

}
