package com.chaekmeokja.acceptance.reminderdailyreview;

import java.sql.Timestamp;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Locale;
import java.util.UUID;
import javax.sql.DataSource;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 복습 푸시의 상태를 DB에서 함께 본다.
 * <ul>
 * <li>{@code reviews}의 {@code push_status}·{@code push_attempts}·{@code push_sent_at}: 보낸 결과를 읽는 API가 없다</li>
 * <li>행을 {@code sending}으로 두기(V27): "선점한 뒤 보내기 전에 서버가 죽은" 장면은 API로 만들 수 없다</li>
 * <li>기기 행 보기: 기기를 읽는 API가 없다(등록·해제만)</li>
 * <li>기기 행 넣기(V40·V41): 지운 계정에 남은 기기, 서버가 주소에 넣지 못하는 토큰처럼 API가 받아 주지 않는 기기를 만든다</li>
 * <li>문장 {@code review_status} 바꾸기(V53): {@code confirmed} 문장을 {@code dismissed}로 바꾸는 API가 없다</li>
 * </ul>
 */
final class PushRows {

    /** 그날 {@code reviews} 행의 푸시 칸들 */
    record Push(String reviewId, String status, int attempts, Instant sentAt) {}

    private final JdbcTemplate jdbc;

    PushRows(DataSource dataSource) {
        this.jdbc = new JdbcTemplate(dataSource);
    }

    /** 이 사용자(us_…)의 이 날짜 행. 행이 하나가 아니면 준비 실패 */
    Push push(String userPublicId, LocalDate reviewDate) {
        List<Push> rows = jdbc.query(
                """
				SELECT r.public_id, r.push_status, r.push_attempts, r.push_sent_at
				FROM reviews r JOIN users u ON u.id = r.user_id
				WHERE u.public_id = ? AND r.review_date = ?
				""",
                (rs, i) -> new Push(
                        rs.getString("public_id"),
                        rs.getString("push_status"),
                        rs.getInt("push_attempts"),
                        rs.getTimestamp("push_sent_at") == null
                                ? null
                                : rs.getTimestamp("push_sent_at").toInstant()),
                userPublicId,
                reviewDate);
        if (rows.size() != 1) {
            throw new IllegalStateException("그날 행이 하나가 아니다: " + rows.size());
        }
        return rows.get(0);
    }

    /** 이 사용자(us_…)의 {@code reviews} 행 수 */
    int reviewCount(String userPublicId) {
        return jdbc.queryForObject("""
				SELECT count(*) FROM reviews r JOIN users u ON u.id = r.user_id WHERE u.public_id = ?
				""", Integer.class, userPublicId);
    }

    /** 선점한 뒤 보내기 전에 죽은 것처럼 그날 행을 {@code sending}으로 둔다(푸시 보내기의 선점 UPDATE와 같은 칸) */
    void markSending(String userPublicId, LocalDate reviewDate, Instant claimedAt) {
        int updated = jdbc.update("""
				UPDATE reviews r SET push_status = 'sending', push_attempts = r.push_attempts + 1, push_claimed_at = ?
				FROM users u WHERE u.id = r.user_id AND u.public_id = ? AND r.review_date = ? AND r.push_status = 'pending'
				""", Timestamp.from(claimedAt), userPublicId, reviewDate);
        if (updated != 1) {
            throw new IllegalStateException("준비: pending인 그날 행이 없다");
        }
    }

    /** 이 기기(deviceId, 대소문자 무관) 행이 있는지 */
    boolean deviceExists(String deviceId) {
        return jdbc.queryForObject(
                        "SELECT count(*) FROM devices WHERE id = ?", Integer.class, deviceId.toLowerCase(Locale.ROOT))
                == 1;
    }

    /** 이 사용자(us_…, 지운 계정도)에게 이 푸시 토큰의 기기 행을 바로 넣고 deviceId를 돌려준다 */
    String insertDevice(String userPublicId, String pushToken, Instant now) {
        String deviceId = UUID.randomUUID().toString();
        Timestamp at = Timestamp.from(now);
        int inserted = jdbc.update("""
				INSERT INTO devices (id, user_id, platform, push_token, app_version, created_at, updated_at)
				SELECT ?, u.id, 'ios', ?, '1.0.0', ?, ? FROM users u WHERE u.public_id = ?
				""", deviceId, pushToken, at, at, userPublicId);
        if (inserted != 1) {
            throw new IllegalStateException("준비: 사용자가 없다");
        }
        return deviceId;
    }

    /** 문장(hl_…)의 {@code review_status}를 바꾼다 */
    void setReviewStatus(String highlightPublicId, String reviewStatus) {
        if (jdbc.update("UPDATE highlights SET review_status = ? WHERE public_id = ?", reviewStatus, highlightPublicId)
                != 1) {
            throw new IllegalStateException("준비: 문장이 없다");
        }
    }
}
