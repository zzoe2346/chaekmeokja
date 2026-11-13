package com.chaekmeokja.acceptance.auth;

import java.sql.Timestamp;
import java.time.Instant;

import javax.sql.DataSource;

import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 동의 기록({@code user_agreements})을 DB에서 직접 넣고 본다(docs/work/2026-11-13-user-ai-consent/spec.md "데이터").
 * <ul>
 * <li>넣기: 이 기능 전의 기록(AI 처리 칸이 빈 행)과, 설정을 바꾸기 전 버전으로 남긴 기록은 API로 만들 수 없다.
 * 서버는 지금 버전의 네 칸만 받기 때문이다</li>
 * <li>보기: 행 수와 옛 행의 칸은 읽는 API가 없다. {@code GET /me}는 가장 최근 행 하나만 보여 준다</li>
 * </ul>
 */
final class AgreementRows {

	private final JdbcTemplate jdbc;

	AgreementRows(DataSource dataSource) {
		this.jdbc = new JdbcTemplate(dataSource);
	}

	/** 이 기능 전에 남긴 기록: 약관·처리방침 버전만 있고 {@code ai_processing_version} 칸을 넣지 않은 행 */
	void insertBeforeAiProcessing(String userPublicId, String termsVersion, String privacyVersion, Instant at) {
		Timestamp time = Timestamp.from(at);
		jdbc.update("""
				INSERT INTO user_agreements (user_id, age_confirmed_at, terms_version, privacy_version, created_at)
				SELECT id, ?, ?, ?, ? FROM users WHERE public_id = ?
				""", time, termsVersion, privacyVersion, time, userPublicId);
	}

	/** 네 칸이 다 있는 기록. 서버 설정이 바뀌기 전의 AI 처리 안내 버전으로 동의한 장면을 만든다 */
	void insertWithAiProcessing(String userPublicId, String termsVersion, String privacyVersion,
			String aiProcessingVersion, Instant at) {
		Timestamp time = Timestamp.from(at);
		jdbc.update("""
				INSERT INTO user_agreements
				    (user_id, age_confirmed_at, terms_version, privacy_version, ai_processing_version, created_at)
				SELECT id, ?, ?, ?, ?, ? FROM users WHERE public_id = ?
				""", time, termsVersion, privacyVersion, aiProcessingVersion, time, userPublicId);
	}

	/** 이 사용자(public_id)의 동의 기록 행 수 */
	int countOf(String userPublicId) {
		return jdbc.queryForObject("""
				SELECT count(*) FROM user_agreements a JOIN users u ON u.id = a.user_id WHERE u.public_id = ?
				""", Integer.class, userPublicId);
	}

	/** 이 사용자의 가장 먼저 남은 행(가장 작은 id)의 {@code ai_processing_version} */
	String firstAiProcessingVersion(String userPublicId) {
		return jdbc.queryForObject("""
				SELECT a.ai_processing_version FROM user_agreements a JOIN users u ON u.id = a.user_id
				WHERE u.public_id = ? ORDER BY a.id LIMIT 1
				""", String.class, userPublicId);
	}

}
