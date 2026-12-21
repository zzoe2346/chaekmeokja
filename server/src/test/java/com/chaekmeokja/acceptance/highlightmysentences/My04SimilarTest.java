package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.My04SimilarSetup.itemIds;
import static com.chaekmeokja.acceptance.highlightmysentences.My04SimilarSetup.scores;
import static com.chaekmeokja.acceptance.highlightmysentences.My04SimilarSetup.similar;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * MY-04 연관 있는 문장을 함께 본다: 임베딩이 가까운 내 다른 문장(다른 책 포함) 최대 3개, 0.5 미만은 뺀다(P-MY-01).
 * 점수는 {@link My04SimilarSetup}의 벡터로 손으로 정한다.
 */
class My04SimilarTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "MY-04 V20 대상과 점수 0.9·0.8·0.7·0.6·0.3인 내 문장(0.8은 다른 책) → 0.9·0.8·0.7 순 3개, 각 score·bookId·bookTitle·page")
    void topThreeAcrossBooks() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My04SimilarSetup embeddings = new My04SimilarSetup(dataSource);
        TestUser user = signUp();
        String bookA = MySentenceSetup.addBook(user, "연관을 찾는 책");
        String bookB = MySentenceSetup.addBook(user, "다른 서가의 책");

        Completed a = MySentenceSetup.complete(
                user, worker, bookA, Page.of("대상 문장", "아주 가까운 문장", "꽤 가까운 문장", "조금 가까운 문장", "먼 문장"));
        Completed b = MySentenceSetup.complete(
                user, worker, bookB, new Page(171, List.of("다른 책의 가까운 문장"), false, List.of(), null));

        String target = rows.confirmed(a.sessionId(), "대상 문장");
        String s90 = rows.confirmed(a.sessionId(), "아주 가까운 문장");
        String s80 = rows.confirmed(b.sessionId(), "다른 책의 가까운 문장");
        String s70 = rows.confirmed(a.sessionId(), "꽤 가까운 문장");
        String s60 = rows.confirmed(a.sessionId(), "조금 가까운 문장");
        String s30 = rows.confirmed(a.sessionId(), "먼 문장");
        embeddings.embed(target, My04SimilarSetup.TARGET);
        embeddings.embed(s90, My04SimilarSetup.SCORE_90);
        embeddings.embed(s80, My04SimilarSetup.SCORE_80);
        embeddings.embed(s70, My04SimilarSetup.SCORE_70);
        embeddings.embed(s60, My04SimilarSetup.SCORE_60);
        embeddings.embed(s30, My04SimilarSetup.SCORE_30);

        JsonNode body = expectJson(similar(user, target), 200);
        assertThat(itemIds(body)).containsExactly(s90, s80, s70);
        assertThat(scores(body)).containsExactly(0.9, 0.8, 0.7);

        JsonNode first = body.get("items").get(0);
        assertThat(first.get("text").asString()).isEqualTo("아주 가까운 문장");
        assertThat(first.get("bookId").asString()).isEqualTo(bookA);
        assertThat(first.get("bookTitle").asString()).isEqualTo("연관을 찾는 책");
        assertThat(first.get("page").asInt()).isEqualTo(158);

        JsonNode otherBook = body.get("items").get(1);
        assertThat(otherBook.get("text").asString()).isEqualTo("다른 책의 가까운 문장");
        assertThat(otherBook.get("bookId").asString()).isEqualTo(bookB);
        assertThat(otherBook.get("bookTitle").asString()).isEqualTo("다른 서가의 책");
        assertThat(otherBook.get("page").asInt()).isEqualTo(171);

        JsonNode third = body.get("items").get(2);
        assertThat(third.get("text").asString()).isEqualTo("꽤 가까운 문장");
        assertThat(third.get("bookId").asString()).isEqualTo(bookA);
        assertThat(third.get("bookTitle").asString()).isEqualTo("연관을 찾는 책");
        assertThat(third.get("page").asInt()).isEqualTo(158);
    }

    @Test
    @DisplayName("MY-04 V64 코사인 0.8349인 후보 → score: 0.83 / 점수가 같은 두 후보 → id 내림차순")
    void roundsScoreAndBreaksTiesById() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My04SimilarSetup embeddings = new My04SimilarSetup(dataSource);
        TestUser user = signUp();
        String bookId = MySentenceSetup.addBook(user, "반올림하는 책");
        Completed c = MySentenceSetup.complete(
                user, worker, bookId, Page.of("대상 문장", "반올림할 문장", "먼저 남긴 같은 점수 문장", "나중에 남긴 같은 점수 문장"));

        String target = rows.confirmed(c.sessionId(), "대상 문장");
        String rounded = rows.confirmed(c.sessionId(), "반올림할 문장");
        String tieA = rows.confirmed(c.sessionId(), "먼저 남긴 같은 점수 문장");
        String tieB = rows.confirmed(c.sessionId(), "나중에 남긴 같은 점수 문장");
        embeddings.embed(target, My04SimilarSetup.TARGET);
        embeddings.embed(rounded, My04SimilarSetup.SCORE_8349);
        embeddings.embed(tieA, My04SimilarSetup.SCORE_90);
        embeddings.embed(tieB, My04SimilarSetup.SCORE_90);

        // 같은 점수의 두 후보는 내부 id가 큰 것이 앞
        String higherId = rows.internalId(tieA) > rows.internalId(tieB) ? tieA : tieB;
        String lowerId = higherId.equals(tieA) ? tieB : tieA;

        JsonNode body = expectJson(similar(user, target), 200);
        assertThat(itemIds(body)).containsExactly(higherId, lowerId, rounded);
        assertThat(scores(body)).containsExactly(0.9, 0.9, 0.83);
    }

    @Test
    @DisplayName("MY-04 P-MY-01 V21 후보가 0.49와 0.3뿐 → items: [] / 0.5인 후보 → 그 하나")
    void dropsBelowMinScore() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My04SimilarSetup embeddings = new My04SimilarSetup(dataSource);
        TestUser user = signUp();
        String bookId = MySentenceSetup.addBook(user, "기준을 보는 책");
        Completed c =
                MySentenceSetup.complete(user, worker, bookId, Page.of("대상 문장", "기준 바로 아래 문장", "먼 문장", "기준에 딱 맞는 문장"));

        String target = rows.confirmed(c.sessionId(), "대상 문장");
        String s49 = rows.confirmed(c.sessionId(), "기준 바로 아래 문장");
        String s30 = rows.confirmed(c.sessionId(), "먼 문장");
        String s50 = rows.confirmed(c.sessionId(), "기준에 딱 맞는 문장");
        embeddings.embed(target, My04SimilarSetup.TARGET);
        embeddings.embed(s49, My04SimilarSetup.SCORE_49);
        embeddings.embed(s30, My04SimilarSetup.SCORE_30);

        JsonNode below = expectJson(similar(user, target), 200);
        assertThat(below.get("items").isArray()).isTrue();
        assertThat(below.get("items")).isEmpty();

        embeddings.embed(s50, My04SimilarSetup.SCORE_50);

        JsonNode atMin = expectJson(similar(user, target), 200);
        assertThat(itemIds(atMin)).containsExactly(s50);
        assertThat(scores(atMin)).containsExactly(0.5);
    }

    @Test
    @DisplayName("MY-04 V22 대상의 임베딩이 없음 → 200 items: []")
    void emptyWhenTargetHasNoEmbedding() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My04SimilarSetup embeddings = new My04SimilarSetup(dataSource);
        TestUser user = signUp();
        String bookId = MySentenceSetup.addBook(user, "아직 임베딩 없는 책");
        Completed c = MySentenceSetup.complete(user, worker, bookId, Page.of("임베딩 없는 대상", "임베딩 있는 문장"));

        String target = rows.confirmed(c.sessionId(), "임베딩 없는 대상");
        String embedded = rows.confirmed(c.sessionId(), "임베딩 있는 문장");
        embeddings.embed(embedded, My04SimilarSetup.SCORE_90);

        JsonNode body = expectJson(similar(user, target), 200);
        assertThat(body.get("items").isArray()).isTrue();
        assertThat(body.get("items")).isEmpty();

        // 대조: 대상에 임베딩이 생기면 그 문장이 나온다
        embeddings.embed(target, My04SimilarSetup.TARGET);
        assertThat(itemIds(expectJson(similar(user, target), 200))).containsExactly(embedded);
    }

    @Test
    @DisplayName("MY-04 V23 점수 0.95인 남의 문장, 지운 문장, dismissed 문장과 0.6인 내 문장 → 내 문장 하나만")
    void onlyMyLiveConfirmedSentences() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My04SimilarSetup embeddings = new My04SimilarSetup(dataSource);
        TestUser user = signUp();
        TestUser other = signUp();
        String bookId = MySentenceSetup.addBook(user, "권한을 보는 책");
        Completed mine = MySentenceSetup.complete(
                user, worker, bookId, Page.of("대상 문장", "지울 문장", "남은 내 문장").withDismissed("고르지 않은 표시 문장"));
        Completed others =
                MySentenceSetup.complete(other, worker, MySentenceSetup.addBook(other, "권한을 보는 책"), Page.of("남의 문장"));

        String target = rows.confirmed(mine.sessionId(), "대상 문장");
        String toDelete = rows.confirmed(mine.sessionId(), "지울 문장");
        String kept = rows.confirmed(mine.sessionId(), "남은 내 문장");
        String dismissed = rows.id(mine.sessionId(), "dismissed", "고르지 않은 표시 문장");
        String othersSentence = rows.confirmed(others.sessionId(), "남의 문장");
        embeddings.embed(target, My04SimilarSetup.TARGET);
        embeddings.embed(toDelete, My04SimilarSetup.SCORE_95);
        embeddings.embed(dismissed, My04SimilarSetup.SCORE_95);
        embeddings.embed(othersSentence, My04SimilarSetup.SCORE_95);
        embeddings.embed(kept, My04SimilarSetup.SCORE_60);

        // 대조: 지우기 전에는 0.95인 그 문장이 먼저 나온다
        assertThat(itemIds(expectJson(similar(user, target), 200))).containsExactly(toDelete, kept);

        rows.markDeleted(toDelete, clock().now());

        JsonNode body = expectJson(similar(user, target), 200);
        assertThat(itemIds(body)).containsExactly(kept);
        assertThat(scores(body)).containsExactly(0.6);
    }

    @Test
    @DisplayName("MY-04 V24 결과에 대상 자신이 없다")
    void excludesTargetItself() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My04SimilarSetup embeddings = new My04SimilarSetup(dataSource);
        TestUser user = signUp();
        String bookId = MySentenceSetup.addBook(user, "자기 자신을 빼는 책");
        Completed c = MySentenceSetup.complete(user, worker, bookId, Page.of("대상 문장", "가까운 문장"));

        String target = rows.confirmed(c.sessionId(), "대상 문장");
        String near = rows.confirmed(c.sessionId(), "가까운 문장");
        embeddings.embed(target, My04SimilarSetup.TARGET);
        embeddings.embed(near, My04SimilarSetup.SCORE_70);

        JsonNode body = expectJson(similar(user, target), 200);
        assertThat(itemIds(body)).doesNotContain(target);
        // 대조: 다른 문장은 나온다(점수 1.0인 자신이 빠져서 빈 것이 아님)
        assertThat(itemIds(body)).containsExactly(near);
    }

    @Test
    @DisplayName("MY-04 V25 남의 문장의 similar → 404")
    void othersHighlightIsNotFound() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My04SimilarSetup embeddings = new My04SimilarSetup(dataSource);
        TestUser owner = signUp();
        TestUser stranger = signUp();
        String bookId = MySentenceSetup.addBook(owner, "주인의 책");
        Completed c = MySentenceSetup.complete(owner, worker, bookId, Page.of("주인의 대상 문장", "주인의 가까운 문장"));
        MySentenceSetup.complete(stranger, worker, MySentenceSetup.addBook(stranger, "남의 책"), Page.of("남의 문장"));

        String target = rows.confirmed(c.sessionId(), "주인의 대상 문장");
        String near = rows.confirmed(c.sessionId(), "주인의 가까운 문장");
        embeddings.embed(target, My04SimilarSetup.TARGET);
        embeddings.embed(near, My04SimilarSetup.SCORE_80);

        expectError(similar(stranger, target), 404, "NOT_FOUND");
        // 대조: 주인은 200으로 본다
        assertThat(itemIds(expectJson(similar(owner, target), 200))).containsExactly(near);
    }

    @Test
    @DisplayName("MY-04 V26 점수 0.9지만 embedding_model이 다른 문장 → 빠짐. 대조: 같은 모델 0.7 → 나옴")
    void onlySameEmbeddingModel() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        My04SimilarSetup embeddings = new My04SimilarSetup(dataSource);
        TestUser user = signUp();
        String bookId = MySentenceSetup.addBook(user, "모델을 보는 책");
        Completed c = MySentenceSetup.complete(user, worker, bookId, Page.of("대상 문장", "옛 모델의 문장", "같은 모델의 문장"));

        String target = rows.confirmed(c.sessionId(), "대상 문장");
        String otherModel = rows.confirmed(c.sessionId(), "옛 모델의 문장");
        String sameModel = rows.confirmed(c.sessionId(), "같은 모델의 문장");
        embeddings.embed(target, My04SimilarSetup.TARGET);
        embeddings.embed(otherModel, My04SimilarSetup.SCORE_90, My04SimilarSetup.OTHER_MODEL);
        embeddings.embed(sameModel, My04SimilarSetup.SCORE_70);

        JsonNode body = expectJson(similar(user, target), 200);
        assertThat(itemIds(body)).containsExactly(sameModel).doesNotContain(otherModel);
        assertThat(scores(body)).containsExactly(0.7);
    }
}
