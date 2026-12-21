package com.chaekmeokja.user.application;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Positive;
import java.time.ZoneId;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.scheduling.support.CronExpression;
import org.springframework.validation.annotation.Validated;

/**
 * 계정 완전 삭제 예약 작업({@code chaekmeokja.account-purge.*}).
 * 기다리는 기간과 기한은 정책 값이라 {@code chaekmeokja.policies}에 있다.
 * <p>
 * {@code cron}과 {@code zone}은 여기서 검사한다. {@code @Scheduled}의 검사는 예약 빈이 있을 때({@code enabled=true})만 돌아서,
 * 끈 채 뜨는 서버에서도 잘못된 값이 남지 않게 한다.
 *
 * @param cron 실행 시각(Spring cron, 초 분 시 일 월 요일)
 * @param zone {@code cron}을 읽는 시간대
 * @param enabled {@code false}면 예약하지 않는다(테스트가 {@link AccountPurger#purge()}를 직접 부른다)
 * @param batchSize 고르기 쿼리 한 번이 가져오는 계정 수. 한 번 실행은 고를 것이 없을 때까지 묶음을 되풀이한다
 */
@Validated
@ConfigurationProperties("chaekmeokja.account-purge")
public record AccountPurgeProperties(
        @NotBlank String cron,
        @NotBlank String zone,
        boolean enabled,
        @Positive int batchSize) {

    public AccountPurgeProperties {
        if (cron == null || !CronExpression.isValidExpression(cron)) {
            throw new IllegalArgumentException("chaekmeokja.account-purge.cron이 cron 식이 아니다");
        }
        if (zone == null || zone.isBlank()) {
            throw new IllegalArgumentException("chaekmeokja.account-purge.zone이 비어 있다");
        }
        ZoneId.of(zone);
    }
}
