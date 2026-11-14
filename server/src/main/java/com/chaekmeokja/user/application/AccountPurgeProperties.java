package com.chaekmeokja.user.application;

import java.time.Duration;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * 계정 완전 삭제 예약 작업({@code chaekmeokja.account-purge.*}, docs/work/2026-11-14-user-account-purge/spec.md "설정").
 * 기다리는 기간과 기한은 정책 값이라 {@code chaekmeokja.policies}에 있다.
 *
 * @param interval 작업 주기
 * @param enabled {@code false}면 예약하지 않는다(테스트가 {@link AccountPurger#purge()}를 직접 부른다)
 * @param batchSize 한 번에 지우는 계정 수
 */
@Validated
@ConfigurationProperties("chaekmeokja.account-purge")
public record AccountPurgeProperties(@NotNull Duration interval, boolean enabled, @Positive int batchSize) {
}
