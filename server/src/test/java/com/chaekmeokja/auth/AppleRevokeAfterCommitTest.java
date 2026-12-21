package com.chaekmeokja.auth;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.doAnswer;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.auth.application.AppleTokenRevoker;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CopyOnWriteArrayList;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean;
import org.springframework.transaction.support.TransactionSynchronizationManager;

/**
 * 애플 해지는 삭제가 커밋된 뒤, 트랜잭션 밖에서 부른다(외부호출). 인수 테스트는 순서를 볼 수 없어서,
 * 해지가 불리는 순간에 트랜잭션이 없는지와 다른 연결에서 삭제가 이미 보이는지를 확인한다.
 */
class AppleRevokeAfterCommitTest extends AcceptanceTest {

    @MockitoSpyBean
    private AppleTokenRevoker revoker;

    @Autowired
    private JdbcTemplate jdbc;

    @Test
    @DisplayName("SET-05 애플 해지가 불릴 때 → 트랜잭션 밖이고, 계정 삭제는 이미 커밋돼 다른 연결에서 보인다")
    void revokeRunsAfterCommit() {
        TestUser user = signUp();
        List<Boolean> inTransaction = new CopyOnWriteArrayList<>();
        List<Integer> deletedSeenElsewhere = new CopyOnWriteArrayList<>();
        doAnswer(call -> {
                    inTransaction.add(TransactionSynchronizationManager.isActualTransactionActive());
                    deletedSeenElsewhere.add(jdbc.queryForObject(
                            "select count(*) from users where public_id = ? and deleted_at is not null",
                            Integer.class,
                            user.id()));
                    return call.callRealMethod();
                })
                .when(revoker)
                .revoke(anyString());

        user.api()
                .method(HttpMethod.DELETE)
                .uri("/me")
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("confirm", "DELETE"))
                .exchange()
                .expectStatus()
                .isAccepted();

        assertThat(inTransaction).containsExactly(false);
        assertThat(deletedSeenElsewhere).containsExactly(1);
    }
}
