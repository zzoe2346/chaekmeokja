package com.chaekmeokja.acceptance.accountpurge;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.AccountPurges;
import com.chaekmeokja.acceptance.support.PhotoStorageContainer;
import com.chaekmeokja.acceptance.support.StorageDeletionRuns;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Duration;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;

/**
 * SET-05 지운 계정의 사진 파일이 저장소에서 지워진다.
 * {@code purge()}가 {@code storage_deletions}에 키를 넣고, 있던 파일 지우기 작업이 지운다.
 * <p>
 * 작업은 짧은 주기로 바꾸지 않고 {@link StorageDeletionRuns}로 한 번씩 직접 부른다. 주기를 바꾸면 컨텍스트가 하나 더 뜨고 그 작업이 다른 테스트의
 * {@code storage_deletions} 줄을 지운다. 한 번에 100줄을 집으므로 함께 쓰는 DB에 다른 테스트의 줄이 쌓여
 * 있어도 A의 키가 빠질 때까지 몇 번 부른다. 파일은 {@link PhotoStorageContainer#exists}로 저장소에 직접 묻는다.
 */
class Set05PurgeStorageFilesTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    @Test
    @DisplayName("SET-05 V2 V1 뒤 파일 지우기 작업이 돌면 → A의 사진 파일 2개가 저장소에 없음 / B의 사진 파일은 있음")
    void purgedAccountsFilesAreRemovedFromStorage() {
        PurgeRows rows = new PurgeRows(dataSource);
        AccountPurges purges = new AccountPurges(context);
        StorageDeletionRuns storageDeletions = new StorageDeletionRuns(context);
        WorkerResults worker = new WorkerResults(dataSource);
        clock().set(PurgeSetup.nextBase());
        PurgeSetup.drain(purges, rows, clock().now());

        TestUser a = signUp();
        TestUser b = signUp();
        PurgeSetup.fullAccount(a, worker, rows, "파일까지 지울 계정의 책", clock().now());
        PurgeSetup.fullAccount(b, worker, rows, "파일이 남을 계정의 책", clock().now());
        List<String> aKeys = rows.owned(rows.internalId(a.id())).storageKeys();
        List<String> bKeys = rows.owned(rows.internalId(b.id())).storageKeys();
        assertThat(aKeys).as("준비: A의 사진 2장").hasSize(2);
        assertThat(bKeys).as("준비: B의 사진 2장").hasSize(2);
        assertThat(aKeys)
                .as("준비: 지우기 전 저장소에 있음")
                .allSatisfy(key -> assertThat(PhotoStorageContainer.exists(key)).isTrue());
        PurgeSetup.deleteAccount(a);

        clock().advance(Duration.ofDays(7));
        purges.purge();
        for (int i = 0; i < 50 && aKeys.stream().anyMatch(key -> rows.deletionsOf(key) > 0); i++) {
            storageDeletions.run();
        }

        assertThat(aKeys)
                .allSatisfy(key ->
                        assertThat(PhotoStorageContainer.exists(key)).as(key).isFalse());
        // 대조: 지우지 않은 B
        assertThat(bKeys)
                .allSatisfy(key ->
                        assertThat(PhotoStorageContainer.exists(key)).as(key).isTrue());
    }
}
