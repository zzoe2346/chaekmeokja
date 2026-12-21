package com.chaekmeokja.sample.domain;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;

/**
 * 한 사용자의 예시 책 만들기를 줄 세우는 잠금. PostgreSQL advisory lock이라 트랜잭션이 끝나면 저절로 풀린다. 아직 행이 없어 행을 잠글 수
 * 없으므로 이것으로 줄을 세운다. 뒤에 온 요청은 앞 요청이 커밋한 행을 보고 그것을 돌려준다.
 */
@Component
public class SampleBookLock {

    /** advisory lock 키의 앞자리. auth의 토큰 잠금(1001)과 다르다 */
    private static final int NAMESPACE = 1002;

    private final JdbcTemplate jdbc;

    SampleBookLock(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** 트랜잭션 안에서 부른다 */
    public void lock(long userId) {
        jdbc.query("select pg_advisory_xact_lock(?, ?)", rs -> null, NAMESPACE, Long.hashCode(userId));
    }
}
