package com.chaekmeokja.acceptance.auth;

import java.time.Instant;
import java.util.List;

import javax.sql.DataSource;

import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 동의 기록({@code user_agreements})을 DB에서 직접 본다(docs/work/2026-11-16-user-agreement-two-checks/spec.md V3, V4, V21).
 * <ul>
 * <li>보기: 행 수와 각 행의 동의 시각은 읽는 API가 없다. {@code GET /me}는 가장 최근 행 하나만 보여 준다</li>
 * <li>고치기: 설정을 바꾸기 전 약관 버전으로 남긴 기록은 API로 만들 수 없다. 서버는 지금 버전만 받는다.
 * 그래서 지금 버전으로 확인한 행의 약관 버전만 옛 값으로 바꾼다(시각 칼럼 이름을 쓰지 않는다)</li>
 * </ul>
 */
final class AgreementRows {

	private final JdbcTemplate jdbc;

	AgreementRows(DataSource dataSource) {
		this.jdbc = new JdbcTemplate(dataSource);
	}

	/** 이 사용자(public_id)의 동의 기록 행 수 */
	int countOf(String userPublicId) {
		return jdbc.queryForObject("""
				SELECT count(*) FROM user_agreements a JOIN users u ON u.id = a.user_id WHERE u.public_id = ?
				""", Integer.class, userPublicId);
	}

	/**
	 * 이 사용자의 행마다 동의 시각(id 순서). 칼럼은 {@code agreed_at}이다. 칼럼 이름을 바꾸는 마이그레이션(V15)은 다음 층이라,
	 * 그 전의 이름 {@code age_confirmed_at}도 같은 칸으로 읽는다(값은 처음부터 동의한 서버 시각, spec "데이터").
	 */
	List<Instant> agreedAtOf(String userPublicId) {
		return jdbc.query("""
				SELECT COALESCE(to_jsonb(a) ->> 'agreed_at', to_jsonb(a) ->> 'age_confirmed_at')::timestamptz AS at
				FROM user_agreements a JOIN users u ON u.id = a.user_id
				WHERE u.public_id = ? ORDER BY a.id
				""", (rs, i) -> rs.getTimestamp("at").toInstant(), userPublicId);
	}

	/** 이 사용자의 모든 행의 약관 버전을 바꾼다. 설정을 바꾸기 전 버전으로 동의한 장면을 만든다 */
	void setTermsVersion(String userPublicId, String termsVersion) {
		jdbc.update("""
				UPDATE user_agreements a SET terms_version = ? FROM users u
				WHERE u.id = a.user_id AND u.public_id = ?
				""", termsVersion, userPublicId);
	}

}
