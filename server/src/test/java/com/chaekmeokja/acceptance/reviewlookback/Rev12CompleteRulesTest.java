package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.reviewlookback.DraftRequests.range;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.reviewlookback.CompleteSetup.Reviewing;
import com.chaekmeokja.acceptance.reviewlookback.HighlightRows.Row;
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
 * REV-12 완료하면 사진마다 임시 저장(없으면 표시 묶음)이 {@code confirmed}, 보여 줬지만 고르지 않은 표시·추천이 {@code dismissed}로
 * 남는다.
 * 표준 사진: 1·2번 형광펜 묶음(opencv), 6번 밑줄 묶음(llm), 추천은 5·8번(2번은 표시라 빠짐).
 */
class Rev12CompleteRulesTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "REV-12 V22 표준 사진에 draft 없이 완료 → 200, savedCount 2, sentenceCount 3, next 칸 없음, confirmed [1~2] highlighter opencv·[6~6] underline llm, dismissed 추천 5·8 none llm, 세션 done, review_completed_at 있음")
    void noDraftConfirmsMarkedGroups() {
        TestUser user = signUp();
        HighlightRows rows = new HighlightRows(dataSource);
        Reviewing s = CompleteSetup.standard(user, new WorkerResults(dataSource), "표시 그대로 마칠 책");
        assertThat(rows.reviewCompletedAt(s.sessionId())).isNull();

        JsonNode completed = CompleteRequests.completed(user, s.sessionId());

        assertThat(completed.get("savedCount").asInt()).isEqualTo(2);
        assertThat(completed.get("sentenceCount").asInt()).isEqualTo(3);
        assertThat(completed.get("next").asString()).isEqualTo("summary");
        assertThat(rows.summaries(s.photoId()))
                .containsExactlyInAnyOrder(
                        "confirmed [1~2] highlighter opencv",
                        "confirmed [6~6] underline llm",
                        "dismissed [5~5] none llm",
                        "dismissed [8~8] none llm");
        Row group = rows.ofPhoto(s.photoId(), "confirmed").stream()
                .filter(r -> r.start() == 1)
                .findFirst()
                .orElseThrow();
        assertThat(group.sentenceCount()).isEqualTo(2);
        assertThat(group.text()).isEqualTo(WorkerResults.text(1) + " " + WorkerResults.text(2));
        assertThat(CompleteRequests.highlightIds(completed))
                .containsExactlyElementsOf(confirmedIdsByStart(rows, s.photoId()));
        assertThat(rows.sessionStatus(s.sessionId())).isEqualTo("done");
        assertThat(rows.reviewCompletedAt(s.sessionId())).isNotNull();
    }

    @Test
    @DisplayName(
            "REV-12 V23 draft [1~1]·[5~5]·[3~3]·직접 입력 1개 → confirmed [1~1] highlighter opencv·[3~3] none user·[5~5] none llm·manual user 범위 null, dismissed [2~2] highlighter·[6~6] underline·추천 8번, highlightIds는 1·3·5·직접 입력 순")
    void draftDecidesConfirmedAndDismissed() {
        TestUser user = signUp();
        HighlightRows rows = new HighlightRows(dataSource);
        Reviewing s = CompleteSetup.standard(user, new WorkerResults(dataSource), "골라서 마칠 책");
        String manual = "사진에 없던 내 문장";
        expectJson(
                DraftRequests.put(
                        user,
                        s.sessionId(),
                        s.photoId(),
                        DraftRequests.body(
                                DraftRequests.ranges(range(1, 1), range(5, 5), range(3, 3)), List.of(manual), false)),
                200);

        JsonNode completed = CompleteRequests.completed(user, s.sessionId());

        assertThat(rows.summaries(s.photoId()))
                .containsExactlyInAnyOrder(
                        "confirmed [1~1] highlighter opencv",
                        "confirmed [3~3] none user",
                        "confirmed [5~5] none llm",
                        "confirmed [-] manual user",
                        "dismissed [2~2] highlighter opencv",
                        "dismissed [6~6] underline llm",
                        "dismissed [8~8] none llm");
        Row manualRow = rows.ofPhoto(s.photoId(), "confirmed").stream()
                .filter(r -> r.start() == null)
                .findFirst()
                .orElseThrow();
        assertThat(manualRow.end()).isNull();
        assertThat(manualRow.text()).isEqualTo(manual);
        assertThat(manualRow.sentenceCount()).isEqualTo(1);
        List<String> expectedOrder = List.of(
                publicIdAt(rows, s.photoId(), 1),
                publicIdAt(rows, s.photoId(), 3),
                publicIdAt(rows, s.photoId(), 5),
                manualRow.publicId());
        assertThat(CompleteRequests.highlightIds(completed)).containsExactlyElementsOf(expectedOrder);
        assertThat(completed.get("savedCount").asInt()).isEqualTo(4);
        assertThat(completed.get("sentenceCount").asInt()).isEqualTo(4);
    }

    @Test
    @DisplayName(
            "REV-12 V24 draft [2~3](묶음 1~2를 넘음) → confirmed [2~3] none user, dismissed에 [1~1] highlighter·[6~6] underline")
    void rangeAcrossGroupIsUserPick() {
        TestUser user = signUp();
        HighlightRows rows = new HighlightRows(dataSource);
        Reviewing s = CompleteSetup.standard(user, new WorkerResults(dataSource), "묶음을 넘겨 고를 책");
        expectJson(DraftRequests.put(user, s.sessionId(), s.photoId(), DraftRequests.selections(range(2, 3))), 200);

        CompleteRequests.completed(user, s.sessionId());

        assertThat(rows.summaries(s.photoId()))
                .containsExactlyInAnyOrder(
                        "confirmed [2~3] none user",
                        "dismissed [1~1] highlighter opencv",
                        "dismissed [6~6] underline llm",
                        "dismissed [5~5] none llm",
                        "dismissed [8~8] none llm");
        Row picked = rows.ofPhoto(s.photoId(), "confirmed").get(0);
        assertThat(picked.sentenceCount()).isEqualTo(2);
        assertThat(picked.text()).isEqualTo(WorkerResults.text(2) + " " + WorkerResults.text(3));
    }

    @Test
    @DisplayName(
            "REV-12 V25 draft { selections: [], manualTexts: [], skipped: false } → confirmed 0행, dismissed는 두 묶음과 두 추천(기본값으로 확정하지 않음)")
    void emptyDraftConfirmsNothing() {
        TestUser user = signUp();
        HighlightRows rows = new HighlightRows(dataSource);
        Reviewing s = CompleteSetup.standard(user, new WorkerResults(dataSource), "다 풀고 마칠 책");
        expectJson(DraftRequests.put(user, s.sessionId(), s.photoId(), DraftRequests.selections()), 200);

        JsonNode completed = CompleteRequests.completed(user, s.sessionId());

        assertThat(rows.ofPhoto(s.photoId(), "confirmed")).isEmpty();
        assertThat(rows.summaries(s.photoId()))
                .containsExactlyInAnyOrder(
                        "dismissed [1~2] highlighter opencv",
                        "dismissed [6~6] underline llm",
                        "dismissed [5~5] none llm",
                        "dismissed [8~8] none llm");
        assertThat(completed.get("savedCount").asInt()).isZero();
    }

    @Test
    @DisplayName("REV-12 V26 skipped 사진 하나뿐 → savedCount 0, next 칸 없음, confirmed 0행, dismissed는 두 묶음과 두 추천")
    void skippedPhotoOnly() {
        TestUser user = signUp();
        HighlightRows rows = new HighlightRows(dataSource);
        Reviewing s = CompleteSetup.standard(user, new WorkerResults(dataSource), "건너뛰고 마칠 책");
        expectJson(
                DraftRequests.put(user, s.sessionId(), s.photoId(), DraftRequests.body(List.of(), List.of(), true)),
                200);

        JsonNode completed = CompleteRequests.completed(user, s.sessionId());

        assertThat(completed.get("savedCount").asInt()).isZero();
        assertThat(completed.get("next").asString()).isEqualTo("summary");
        assertThat(CompleteRequests.highlightIds(completed)).isEmpty();
        assertThat(rows.ofPhoto(s.photoId(), "confirmed")).isEmpty();
        assertThat(rows.summaries(s.photoId()))
                .containsExactlyInAnyOrder(
                        "dismissed [1~2] highlighter opencv",
                        "dismissed [6~6] underline llm",
                        "dismissed [5~5] none llm",
                        "dismissed [8~8] none llm");
    }

    @Test
    @DisplayName("REV-12 V27 low_ocr 사진에 직접 입력 2개 → confirmed 2행(manual), sentenceCount 2")
    void lowOcrManualTexts() {
        TestUser user = signUp();
        HighlightRows rows = new HighlightRows(dataSource);
        String sessionId = MoreSessions.startSession(user, "글자를 못 읽은 책");
        String photoId = ReviewSetup.registerPhoto(user, sessionId, 1);
        ReviewSetup.endSession(user, sessionId);
        new WorkerResults(dataSource).finish(photoId, "low_ocr", List.of());
        expectJson(
                DraftRequests.put(
                        user,
                        sessionId,
                        photoId,
                        DraftRequests.body(List.of(), List.of("첫 번째 옮겨 적은 문장", "두 번째 옮겨 적은 문장"), false)),
                200);

        JsonNode completed = CompleteRequests.completed(user, sessionId);

        assertThat(rows.summaries(photoId))
                .containsExactlyInAnyOrder("confirmed [-] manual user", "confirmed [-] manual user");
        assertThat(rows.ofPhoto(photoId).stream().map(Row::text))
                .containsExactlyInAnyOrder("첫 번째 옮겨 적은 문장", "두 번째 옮겨 적은 문장");
        assertThat(completed.get("savedCount").asInt()).isEqualTo(2);
        assertThat(completed.get("sentenceCount").asInt()).isEqualTo(2);
        assertThat(completed.get("next").asString()).isEqualTo("summary");
    }

    /** 이 사진의 범위가 있는 confirmed 행의 공개 ID, start 순 */
    private static List<String> confirmedIdsByStart(HighlightRows rows, String photoId) {
        return rows.ofPhoto(photoId, "confirmed").stream()
                .filter(r -> r.start() != null)
                .sorted(java.util.Comparator.comparing(Row::start))
                .map(Row::publicId)
                .toList();
    }

    /** 이 사진에서 이 start로 시작하는 confirmed 행의 공개 ID */
    private static String publicIdAt(HighlightRows rows, String photoId, int start) {
        return rows.ofPhoto(photoId, "confirmed").stream()
                .filter(r -> r.start() != null && r.start() == start)
                .findFirst()
                .orElseThrow(() -> new AssertionError("confirmed 행이 없다: " + start))
                .publicId();
    }
}
