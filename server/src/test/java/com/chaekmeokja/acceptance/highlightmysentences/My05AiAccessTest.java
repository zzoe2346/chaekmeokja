package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.TextCorrectorTest;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.LocalDate;
import java.time.ZoneOffset;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * AI로 고치기의 대상 확인: 대상이 아니면 404이고
 * 횟수를 세지 않으며 LLM도 부르지 않는다. 지운 문장은 DELETE API 대신 칸을 직접 쓴다({@link MySentenceRows#markDeleted}).
 */
class My05AiAccessTest extends TextCorrectorTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("MY-05 V56 남의 문장·지운 문장·dismissed 문장 → 404, 교정기 호출 0, 횟수 그대로. 대조: 내 문장 → 200")
    void hiddenSentencesAreNotCorrected() {
        TestUser owner = signUp();
        TestUser stranger = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows sentences = new MySentenceRows(dataSource);
        My05AiRows rows = new My05AiRows(dataSource);
        String bookId = MySentenceSetup.addBook(owner, "대상을 가리는 책");
        Completed c = MySentenceSetup.complete(
                owner, worker, bookId, Page.of("내가 남긴 문장이다.", "곧 지울 문장이다.").withDismissed("고르지 않은 문장이다."));
        String mine = sentences.confirmed(c.sessionId(), "내가 남긴 문장이다.");
        String deleted = sentences.confirmed(c.sessionId(), "곧 지울 문장이다.");
        sentences.markDeleted(deleted, clock().now());
        String dismissed = sentences.id(c.sessionId(), "dismissed", "고르지 않은 문장이다.");
        LocalDate today = LocalDate.ofInstant(clock().now(), ZoneOffset.UTC);
        corrector().echo();

        expectError(My05AiRequests.correct(stranger, mine), 404, "NOT_FOUND");
        expectError(My05AiRequests.correct(owner, deleted), 404, "NOT_FOUND");
        expectError(My05AiRequests.correct(owner, dismissed), 404, "NOT_FOUND");

        assertThat(corrector().calls()).isZero();
        assertThat(rows.usage(owner.id(), today)).isNull();
        assertThat(rows.usage(stranger.id(), today)).isNull();

        // 대조: 내 문장은 고쳐 본다
        expectJson(My05AiRequests.correct(owner, mine), 200);
        assertThat(corrector().calls()).isEqualTo(1);
        assertThat(rows.usage(owner.id(), today)).isEqualTo(1);
        assertThat(rows.usage(stranger.id(), today)).isNull();
    }
}
