package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.WorkerResults.text;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.My05AiSetup.Done;
import com.chaekmeokja.acceptance.highlightmysentences.My05AiSetup.Range;
import com.chaekmeokja.acceptance.support.FakeTextCorrector.Request;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.TextCorrectorTest;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * AI로 고치기에 보내는 글(R2): 지금 보이는 글과 같은 사진의 앞뒤 2문장만. 사용자 ID·이메일·책 제목은 보내지 않는다. 맥락 문장은 페이지 문장
 * ({@code page_sentences})의 {@code idx}로 정하므로 글이 {@link WorkerResults#text(int)}인 문장 10개(0~9) 사진을 쓴다.
 * 가짜가 받은 입력의 모양은 {@link com.chaekmeokja.acceptance.support.FakeTextCorrector}에 있다.
 */
class My05AiContextTest extends TextCorrectorTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "MY-05 V49 교정기가 받은 입력: idx 5 → 고친 글과 3·4·6·7 / idx 0 → 1·2만 / idx 5~6 → 맥락 3·4·7·8, 5·6은 보이는 글에만 / 직접 입력 → 맥락 없음 / 어느 입력에도 사용자 ID·이메일·책 제목이 없다")
    void sendsVisibleTextAndNeighboursOnly() {
        TestUser user = signUp();
        String email = user.identity().email();
        String title = "맥락으로 보낼 수 없는 책 제목";
        WorkerResults worker = new WorkerResults(dataSource);
        My05AiRows rows = new My05AiRows(dataSource);
        MySentenceRows sentences = new MySentenceRows(dataSource);
        String manualText = "손으로 옮겨 적은 문장이다.";
        String bookId = MySentenceSetup.addBook(user, title);
        corrector().echo();

        // idx 5, 고친 글이 있다
        Done five = My05AiSetup.complete(
                user, worker, bookId, My05AiSetup.numberedPage(10), List.of(Range.of(5)), List.of());
        String fiveId = rows.fromIdx(five.sessionId(), 5);
        String edited = "페이지의 5번 문장이에요.";
        sentences.markEdited(fiveId, edited);
        expectJson(My05AiRequests.correct(user, fiveId), 200);
        Request fiveInput = corrector().lastRequest();
        assertThat(fiveInput.target()).isEqualTo(edited);
        assertThat(fiveInput.contexts()).containsExactly(text(3), text(4), text(6), text(7));

        // idx 0: 앞은 범위 밖이라 잘린다
        Done zero = My05AiSetup.complete(
                user, worker, bookId, My05AiSetup.numberedPage(10), List.of(Range.of(0)), List.of());
        expectJson(My05AiRequests.correct(user, rows.fromIdx(zero.sessionId(), 0)), 200);
        Request zeroInput = corrector().lastRequest();
        assertThat(zeroInput.target()).isEqualTo(text(0));
        assertThat(zeroInput.contexts()).containsExactly(text(1), text(2));

        // idx 5~6 두 문장: 둘은 보이는 글에만 있다
        Done range = My05AiSetup.complete(
                user, worker, bookId, My05AiSetup.numberedPage(10), List.of(new Range(5, 6)), List.of());
        String rangeId = rows.fromIdx(range.sessionId(), 5);
        expectJson(My05AiRequests.correct(user, rangeId), 200);
        Request rangeInput = corrector().lastRequest();
        assertThat(rangeInput.target()).isEqualTo(rows.highlight(rangeId).get("text"));
        assertThat(rangeInput.target()).contains(text(5)).contains(text(6));
        assertThat(rangeInput.contexts()).containsExactly(text(3), text(4), text(7), text(8));

        // 직접 입력: 맥락이 없다
        Done manual = My05AiSetup.complete(
                user, worker, bookId, My05AiSetup.numberedPage(10), List.of(), List.of(manualText));
        expectJson(My05AiRequests.correct(user, rows.manual(manual.sessionId(), manualText)), 200);
        Request manualInput = corrector().lastRequest();
        assertThat(manualInput.target()).isEqualTo(manualText);
        assertThat(manualInput.contexts()).isEmpty();

        List<Request> all = corrector().requests();
        assertThat(all).hasSize(4);
        for (Request request : all) {
            for (String sent : request.allTexts()) {
                assertThat(sent).doesNotContain(user.id()).doesNotContain(email).doesNotContain(title);
            }
        }
    }
}
