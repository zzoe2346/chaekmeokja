package com.chaekmeokja.acceptance.accountpurge;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.util.Map;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.AccountPurges;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;

/**
 * SET-05 지운 계정은 7일 안에 {@code users} 행과 그 계정을 가리키는 모든 표의 행이 없어진다. 지우지 않은 계정은 그대로다
 * (docs/work/2026-11-14-user-account-purge/spec.md "지우는 곳", V1).
 */
class Set05PurgeAllRowsTest extends AcceptanceTest {

	@Autowired
	private DataSource dataSource;

	@Autowired
	private ApplicationContext context;

	@Test
	@DisplayName("SET-05 V1 모든 표에 행이 있는 계정 A를 지우고 7일 뒤 purge() → A의 users 행 0, 지우는 곳 표마다 A 행 0, A의 사진·문장·해보기 ID로 page_sentences·review_drafts·processing_jobs·action_sources 0 / 지우지 않은 B는 표마다 행 수 그대로")
	void purgeRemovesEveryRowOfDeletedAccount() {
		PurgeRows rows = new PurgeRows(dataSource);
		AccountPurges purges = new AccountPurges(context);
		WorkerResults worker = new WorkerResults(dataSource);
		clock().set(PurgeSetup.nextBase());
		PurgeSetup.drain(purges, rows, clock().now());

		TestUser a = signUp();
		TestUser b = signUp();
		PurgeSetup.fullAccount(a, worker, rows, "지울 계정의 책", clock().now());
		PurgeSetup.fullAccount(b, worker, rows, "남을 계정의 책", clock().now());
		long aId = rows.internalId(a.id());
		long bId = rows.internalId(b.id());
		assertThat(rows.counts(aId)).as("준비: A는 모든 표에 행이 있다").allSatisfy((table, n) -> assertThat(n).as(table).isPositive());
		assertThat(rows.counts(bId)).as("준비: B도 같은 데이터").allSatisfy((table, n) -> assertThat(n).as(table).isPositive());
		PurgeRows.Owned aOwned = rows.owned(aId);
		PurgeSetup.deleteAccount(a);
		Map<String, Long> bBefore = rows.counts(bId);

		clock().advance(Duration.ofDays(7));
		purges.purge();

		assertThat(rows.counts(aId)).as("A").allSatisfy((table, n) -> assertThat(n).as(table).isZero());
		assertThat(rows.countIn("page_images", "id", aOwned.imageIds())).isZero();
		assertThat(rows.countIn("page_sentences", "image_id", aOwned.imageIds())).isZero();
		assertThat(rows.countIn("review_drafts", "image_id", aOwned.imageIds())).isZero();
		assertThat(rows.countIn("processing_jobs", "id", aOwned.jobIds())).isZero();
		assertThat(rows.countIn("highlights", "id", aOwned.highlightIds())).isZero();
		assertThat(rows.countIn("action_items", "id", aOwned.actionIds())).isZero();
		assertThat(rows.countIn("action_sources", "action_id", aOwned.actionIds())).isZero();
		assertThat(rows.countIn("action_sources", "highlight_id", aOwned.highlightIds())).isZero();
		// 대조: 지우지 않은 B
		assertThat(rows.counts(bId)).isEqualTo(bBefore);
	}

}
