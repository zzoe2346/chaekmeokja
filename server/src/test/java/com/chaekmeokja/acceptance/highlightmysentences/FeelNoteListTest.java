package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.save;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 문장 탭 한 장씩 보기는 문장 아래에 한 줄 감상을 보인다. 장마다 상세를 부르지 않게 목록 줄에 {@code feelingNote}로 싣는다.
 */
class FeelNoteListTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "한 줄 감상을 남긴 문장, 울림만 남긴 문장, 감상 없는 문장 GET /highlights → feelingNote \"같은 방향을 보는 일\" / 대조: 울림만은 칸 없음, 감상 없음은 칸 없음")
    void listShowsFeelingNote() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        TestUser user = signUp();
        Completed c = MySentenceSetup.complete(
                user,
                worker,
                MySentenceSetup.addBook(user, "감상 글 목록 책"),
                Page.of("감상 글을 남긴 문장", "울림만 남긴 문장", "아무것도 없는 문장").highlighted());
        String noted = rows.confirmed(c.sessionId(), "감상 글을 남긴 문장");
        String ratedOnly = rows.confirmed(c.sessionId(), "울림만 남긴 문장");
        String plain = rows.confirmed(c.sessionId(), "아무것도 없는 문장");
        expectJson(save(user, noted, 4, List.of(), "같은 방향을 보는 일"), 200);
        expectJson(save(user, ratedOnly, 3, List.of(), ""), 200);

        JsonNode body = expectJson(user.api().get().uri("/highlights").exchange(), 200);

        Map<String, JsonNode> byId = new HashMap<>();
        body.get("items").forEach(item -> byId.put(item.get("id").asString(), item));
        assertThat(byId.get(noted).get("feelingNote").asString()).isEqualTo("같은 방향을 보는 일");
        assertThat(byId.get(ratedOnly).has("feelingNote")).isFalse();
        assertThat(byId.get(plain).has("feelingNote")).isFalse();
    }
}
