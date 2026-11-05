package com.chaekmeokja.photo.domain;

import java.util.Optional;

import org.springframework.data.jpa.repository.JpaRepository;

/**
 * 찾는 메서드는 모두 사용자 ID를 함께 받는다. 남의 사진은 없는 사진과 같다(404).
 */
public interface PageImageRepository extends JpaRepository<PageImage, Long> {

	Optional<PageImage> findByPublicIdAndUserId(String publicId, Long userId);

}
