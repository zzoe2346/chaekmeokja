package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.HighlightListRequests.itemIds;
import static com.chaekmeokja.acceptance.highlightmysentences.HighlightListRequests.itemTexts;
import static com.chaekmeokja.acceptance.highlightmysentences.HighlightListRequests.list;
import static com.chaekmeokja.acceptance.highlightmysentences.HighlightListRequests.search;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * MY-02 문장을 검색한다: 보이는 글(고친 글이 있으면 그것), 책 제목, 저자의 부분 일치. {@code %}·{@code _}는 글자 그대로,
 * {@code q}는 100자까지( {@code q}).
 */
class My02HighlightSearchTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("MY-02 V8 q=기억 → 본문에 \"기억\"이 든 문장만 / 아무 데도 없는 낱말 → 200 items: []")
    void searchesBody() {
        WorkerResults worker = new WorkerResults(dataSource);
        TestUser user = signUp();
        String bookId = MySentenceSetup.addBook(user, "찾아 볼 책", "찾는 사람");
        MySentenceSetup.complete(user, worker, bookId, Page.of("오래된 기억은 흐려진다.", "질문은 답보다 오래 남는다.", "그날의 기억이 떠올랐다."));

        assertThat(itemTexts(expectJson(search(user, "기억"), 200)))
                .containsExactlyInAnyOrder("오래된 기억은 흐려진다.", "그날의 기억이 떠올랐다.");
        // 대조: q 없이는 셋 모두
        assertThat(itemTexts(expectJson(list(user), 200))).hasSize(3);

        assertThat(expectJson(search(user, "코끼리"), 200).get("items")).isEmpty();
    }

    @Test
    @DisplayName("MY-02 V9 고친 글에만 있는 낱말 → 찾음 / 원문에만 있고 고친 글에는 없는 낱말 → 못 찾음")
    void searchesEditedText() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        String bookId = MySentenceSetup.addBook(user, "고쳐 찾는 책");
        Completed c = MySentenceSetup.complete(user, worker, bookId, Page.of("오타투성이 원래 문장", "오타투성이 아닌 멀쩡한 문장"));
        String edited = rows.confirmed(c.sessionId(), "오타투성이 원래 문장");
        String untouched = rows.confirmed(c.sessionId(), "오타투성이 아닌 멀쩡한 문장");
        rows.markEdited(edited, "말끔하게 고친 문장");

        assertThat(itemIds(expectJson(search(user, "말끔하게"), 200))).containsExactly(edited);
        // 원문에만 있는 낱말: 고친 문장은 빠지고, 대조로 고치지 않은 문장은 그 낱말로 찾아진다
        assertThat(itemIds(expectJson(search(user, "오타투성이"), 200))).containsExactly(untouched);
    }

    @Test
    @DisplayName("MY-02 V10 책 제목 일부 → 그 책 문장 모두 / 저자 일부 → 그 책 문장 모두 / 본문·제목·저자 어디에도 없는 낱말 → []")
    void searchesBookTitleAndAuthor() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        String whaleBook = MySentenceSetup.addBook(user, "푸른 고래 이야기", "김파도");
        String forestBook = MySentenceSetup.addBook(user, "숲길 산책 노트", "이나무");
        Completed whale = MySentenceSetup.complete(user, worker, whaleBook, Page.of("첫째로 남긴 문장", "둘째로 남긴 문장"));
        Completed forest = MySentenceSetup.complete(user, worker, forestBook, Page.of("셋째로 남긴 문장"));
        String w1 = rows.confirmed(whale.sessionId(), "첫째로 남긴 문장");
        String w2 = rows.confirmed(whale.sessionId(), "둘째로 남긴 문장");
        String f1 = rows.confirmed(forest.sessionId(), "셋째로 남긴 문장");

        assertThat(itemIds(expectJson(search(user, "고래"), 200))).containsExactlyInAnyOrder(w1, w2);
        assertThat(itemIds(expectJson(search(user, "파도"), 200))).containsExactlyInAnyOrder(w1, w2);
        // 대조: 다른 책의 제목·저자로는 그 책 문장
        assertThat(itemIds(expectJson(search(user, "산책"), 200))).containsExactly(f1);
        assertThat(itemIds(expectJson(search(user, "나무"), 200))).containsExactly(f1);

        assertThat(expectJson(search(user, "사막"), 200).get("items")).isEmpty();
    }

    @Test
    @DisplayName("MY-02 V11 q=% → %가 든 문장만(없으면 []), q=_도 같다. 대조: q 없음 → 모두")
    void escapesLikeWildcards() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        String bookId = MySentenceSetup.addBook(user, "기호가 든 책");
        Completed c = MySentenceSetup.complete(
                user, worker, bookId, Page.of("성공률이 100%에 가깝다.", "변수 이름은 snake_case로 쓴다.", "기호가 없는 평범한 문장."));
        String percent = rows.confirmed(c.sessionId(), "성공률이 100%에 가깝다.");
        String underscore = rows.confirmed(c.sessionId(), "변수 이름은 snake_case로 쓴다.");
        String plain = rows.confirmed(c.sessionId(), "기호가 없는 평범한 문장.");

        assertThat(itemIds(expectJson(search(user, "%"), 200))).containsExactly(percent);
        assertThat(itemIds(expectJson(search(user, "_"), 200))).containsExactly(underscore);
        // 대조: q 없음 → 모두
        assertThat(itemIds(expectJson(list(user), 200))).containsExactlyInAnyOrder(percent, underscore, plain);

        // 기호가 든 문장이 없으면 []
        TestUser noSymbols = signUp();
        MySentenceSetup.complete(
                noSymbols, worker, MySentenceSetup.addBook(noSymbols, "기호 없는 책"), Page.of("기호 없는 첫 문장", "기호 없는 둘째 문장"));
        assertThat(expectJson(search(noSymbols, "%"), 200).get("items")).isEmpty();
        assertThat(expectJson(search(noSymbols, "_"), 200).get("items")).isEmpty();
        assertThat(itemIds(expectJson(list(noSymbols), 200))).hasSize(2);
    }

    @Test
    @DisplayName("MY-02 V12 q 101자 → 422 / 100자 → 200 / 공백만 → 거르지 않은 목록")
    void queryLength() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        String bookId = MySentenceSetup.addBook(user, "길이를 재는 책");
        Completed c = MySentenceSetup.complete(user, worker, bookId, Page.of("짧은 첫 문장", "짧은 둘째 문장"));
        String s1 = rows.confirmed(c.sessionId(), "짧은 첫 문장");
        String s2 = rows.confirmed(c.sessionId(), "짧은 둘째 문장");

        expectError(search(user, "가".repeat(101)), 422, "VALIDATION_FAILED");
        assertThat(expectJson(search(user, "가".repeat(100)), 200).get("items")).isEmpty();
        assertThat(itemIds(expectJson(search(user, "   "), 200))).containsExactlyInAnyOrder(s1, s2);
    }

    @Test
    @DisplayName("MY-02 V13 q와 bookId를 함께 → 둘 다 맞는 문장만")
    void queryWithBook() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        String bookA = MySentenceSetup.addBook(user, "함께 거르는 A책");
        String bookB = MySentenceSetup.addBook(user, "함께 거르는 B책");
        Completed a = MySentenceSetup.complete(user, worker, bookA, Page.of("A책의 여름 문장", "A책의 겨울 문장"));
        Completed b = MySentenceSetup.complete(user, worker, bookB, Page.of("B책의 여름 문장"));
        String aSummer = rows.confirmed(a.sessionId(), "A책의 여름 문장");
        String aWinter = rows.confirmed(a.sessionId(), "A책의 겨울 문장");
        String bSummer = rows.confirmed(b.sessionId(), "B책의 여름 문장");

        assertThat(itemIds(expectJson(list(user, Map.of("q", "여름", "bookId", bookA)), 200)))
                .containsExactly(aSummer);
        // 대조: 하나씩만 주면 더 넓다
        assertThat(itemIds(expectJson(search(user, "여름"), 200))).containsExactlyInAnyOrder(aSummer, bSummer);
        assertThat(itemIds(expectJson(list(user, Map.of("bookId", bookA)), 200)))
                .containsExactlyInAnyOrder(aSummer, aWinter);
    }

    @Test
    @DisplayName("MY-02 V14 B 책 제목으로 A가 검색 → B의 문장이 나오지 않음")
    void searchDoesNotCrossUsers() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser a = signUp();
        TestUser b = signUp();
        Completed ca = MySentenceSetup.complete(a, worker, MySentenceSetup.addBook(a, "A만의 정원"), Page.of("A가 남긴 문장"));
        Completed cb = MySentenceSetup.complete(b, worker, MySentenceSetup.addBook(b, "B만의 등대"), Page.of("B가 남긴 문장"));
        String aId = rows.confirmed(ca.sessionId(), "A가 남긴 문장");
        String bId = rows.confirmed(cb.sessionId(), "B가 남긴 문장");

        assertThat(itemIds(expectJson(search(a, "등대"), 200))).isEmpty();
        // 대조: B는 그 제목으로 자기 문장을 찾고, A는 자기 책 제목으로 자기 문장을 찾는다
        assertThat(itemIds(expectJson(search(b, "등대"), 200))).containsExactly(bId);
        assertThat(itemIds(expectJson(search(a, "정원"), 200)))
                .containsExactly(aId)
                .doesNotContain(bId);
    }
}
