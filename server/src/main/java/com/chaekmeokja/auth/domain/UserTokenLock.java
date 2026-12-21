package com.chaekmeokja.auth.domain;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;

/**
 * 한 사용자의 리프레시 토큰 변경(갱신, 탈취 감지 전체 폐기, 로그아웃)을 줄 세우는 잠금. PostgreSQL advisory lock이라
 * 트랜잭션이 끝나면 저절로 풀린다.
 * <p>
 * 줄을 세우지 않으면, 탈취 감지의 "모두 폐기"가 다른 기기 갱신이 아직 커밋하지 않은 새 토큰을 보지 못하고 지나가
 * 그 토큰이 살아남는다. 사용자 행(users)을 잠그지 않는 이유는 user 모듈의 표라서다.
 */
@Component
public class UserTokenLock {

    /** advisory lock 키의 앞자리. 다른 기능이 advisory lock을 쓰면 다른 값을 쓴다 */
    private static final int NAMESPACE = 1001;

    private final JdbcTemplate jdbc;

    UserTokenLock(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** 트랜잭션 안에서 부른다. 같은 사용자의 다른 트랜잭션이 끝날 때까지 기다린다(다른 사용자와 키가 겹치면 같이 기다릴 뿐 틀리지는 않는다) */
    public void lock(long userId) {
        jdbc.query("select pg_advisory_xact_lock(?, ?)", rs -> null, NAMESPACE, Long.hashCode(userId));
    }
}
