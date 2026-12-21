package com.chaekmeokja.book;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.Map;
import java.util.concurrent.CopyOnWriteArrayList;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.context.event.EventListener;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.support.TransactionSynchronizationManager;

/**
 * 책 삭제의 BookDeleted 이벤트(P-DATA-02). 나중에 각 모듈이 붙일 리스너 자리를
 * 테스트용 리스너로 채워, 같은 트랜잭션에서 받는지와 리스너가 실패하면 책 행이 남는지 본다. DB를 보므로 인수 테스트 밖에 둔다.
 */
@Import(BookDeletedEventTest.Listener.class)
class BookDeletedEventTest extends AcceptanceTest {

    @Autowired
    private JdbcTemplate jdbc;

    @Autowired
    private Recorder recorder;

    @AfterEach
    void reset() {
        recorder.received.clear();
        recorder.fail = false;
    }

    @Test
    @DisplayName("P-DATA-02 책을 지우면 → 리스너가 그 책의 내부 ID로 BookDeleted를 한 번 받는다. 트랜잭션 안이고, 그때 books 행은 아직 있다")
    void listenerRunsInSameTransactionBeforeRowDeleted() {
        TestUser user = signUp();
        String bookId = addBook(user, "이벤트 볼 책");
        long internalId = jdbc.queryForObject("select id from books where public_id = ?", Long.class, bookId);

        user.api()
                .delete()
                .uri("/books/{bookId}", bookId)
                .exchange()
                .expectStatus()
                .isNoContent();

        assertThat(recorder.received).hasSize(1);
        Received received = recorder.received.get(0);
        assertThat(received.bookId()).isEqualTo(internalId);
        assertThat(received.inTransaction()).isTrue();
        assertThat(received.rowsAtThatTime()).isEqualTo(1);
        assertThat(count(bookId)).isZero();
    }

    @Test
    @DisplayName("P-DATA-02 리스너가 예외를 던지면 → books 행이 남는다(한 트랜잭션), 그 책은 상세에 그대로 보인다")
    void listenerFailureKeepsBook() {
        TestUser user = signUp();
        String bookId = addBook(user, "남아야 할 책");
        recorder.fail = true;

        user.api()
                .delete()
                .uri("/books/{bookId}", bookId)
                .exchange()
                .expectStatus()
                .is5xxServerError();

        assertThat(count(bookId)).isEqualTo(1);
        recorder.fail = false;
        expectJson(user.api().get().uri("/books/{bookId}", bookId).exchange(), 200);
    }

    private String addBook(TestUser user, String title) {
        return expectJson(
                        user.api()
                                .post()
                                .uri("/books")
                                .contentType(MediaType.APPLICATION_JSON)
                                .body(Map.of("title", title))
                                .exchange(),
                        201)
                .get("id")
                .asString();
    }

    private int count(String bookId) {
        return jdbc.queryForObject("select count(*) from books where public_id = ?", Integer.class, bookId);
    }

    record Received(long bookId, boolean inTransaction, int rowsAtThatTime) {}

    /** 나중에 각 모듈이 붙일 리스너 자리. 받은 이벤트와 그때의 상태를 남기고, {@link #fail}이면 실패한다 */
    static class Recorder {

        final CopyOnWriteArrayList<Received> received = new CopyOnWriteArrayList<>();

        volatile boolean fail;

        private final JdbcTemplate jdbc;

        Recorder(JdbcTemplate jdbc) {
            this.jdbc = jdbc;
        }

        @EventListener
        public void on(BookDeleted event) {
            int rows = jdbc.queryForObject("select count(*) from books where id = ?", Integer.class, event.bookId());
            received.add(
                    new Received(event.bookId(), TransactionSynchronizationManager.isActualTransactionActive(), rows));
            if (fail) {
                throw new IllegalStateException("리스너 실패 흉내");
            }
        }
    }

    @TestConfiguration(proxyBeanMethods = false)
    static class Listener {

        @Bean
        Recorder recorder(JdbcTemplate jdbc) {
            return new Recorder(jdbc);
        }
    }
}
