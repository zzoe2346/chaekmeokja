package com.chaekmeokja.acceptance.drawer;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 스캔 세션(탭 바의 스캔 버튼으로 사진만 찍은 세션). 독서가 아니므로 기록의 읽은 시간·횟수·날과 책 상세의 세션 목록에서 빠진다.
 * 스캔 세션에서 남긴 문장은 다른 문장과 같이 센다.
 */
class ScanSessionTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "POST /sessions {bookId, scan:true} → 201 scan true, GET도 true / 대조: scan 없이·scan false로 책 세션 → scan false")
    void startWithScanFlag() {
        TestUser user = signUp();
        String scanBook = DrawerRequests.addBook(user, "스캔한 책");
        JsonNode scanned = expectJson(DrawerRequests.start(user, Map.of("bookId", scanBook, "scan", true)), 201);
        assertThat(scanned.get("scan").asBoolean()).isTrue();
        assertThat(scanned.get("bookId").asString()).isEqualTo(scanBook);
        String scanId = scanned.get("id").asString();
        assertThat(expectJson(DrawerRequests.get(user.api(), scanId), 200)
                        .get("scan")
                        .asBoolean())
                .isTrue();
        expectJson(DrawerRequests.end(user, scanId), 200);

        String readBook = DrawerRequests.addBook(user, "읽은 책");
        JsonNode reading = expectJson(DrawerRequests.start(user, Map.of("bookId", readBook)), 201);
        assertThat(reading.get("scan").asBoolean()).isFalse();
        expectJson(DrawerRequests.end(user, reading.get("id").asString()), 200);

        String otherBook = DrawerRequests.addBook(user, "scan false로 읽은 책");
        JsonNode explicit = expectJson(DrawerRequests.start(user, Map.of("bookId", otherBook, "scan", false)), 201);
        assertThat(explicit.get("scan").asBoolean()).isFalse();
    }

    @Test
    @DisplayName("bookId 없이 POST /sessions({}·{scan:false}) → 201 scan true / 대조: 책 세션은 scan false")
    void bookLessIsAlwaysScan() {
        TestUser user = signUp();
        assertThat(expectJson(DrawerRequests.start(user, Map.of()), 201)
                        .get("scan")
                        .asBoolean())
                .isTrue();
        assertThat(expectJson(DrawerRequests.start(user, Map.of("scan", false)), 201)
                        .get("scan")
                        .asBoolean())
                .isTrue();

        String bookId = DrawerRequests.addBook(user, "책 세션");
        assertThat(expectJson(DrawerRequests.start(user, Map.of("bookId", bookId)), 201)
                        .get("scan")
                        .asBoolean())
                .isFalse();
    }

    @Test
    @DisplayName("결산 GET /sessions/{id}/summary: 스캔 세션(책 있음·책 없음) → scan true / 대조: 읽기 세션 → scan false")
    void summaryScanFlag() {
        TestUser user = signUp();
        String scanBook = DrawerRequests.addBook(user, "결산 스캔 책");
        String scanId = expectJson(DrawerRequests.start(user, Map.of("bookId", scanBook, "scan", true)), 201)
                .get("id")
                .asString();
        DrawerRequests.registerPhoto(user, scanId, 1);
        expectJson(DrawerRequests.end(user, scanId), 200);
        String drawerId = DrawerRequests.startWithoutBook(user);
        DrawerRequests.registerPhoto(user, drawerId, 1);
        expectJson(DrawerRequests.end(user, drawerId), 200);
        String readBook = DrawerRequests.addBook(user, "결산 읽은 책");
        String readId = DrawerRequests.startWithBook(user, readBook);
        expectJson(DrawerRequests.end(user, readId), 200);

        assertThat(expectJson(DrawerRequests.summary(user, scanId), 200)
                        .get("scan")
                        .asBoolean())
                .isTrue();
        assertThat(expectJson(DrawerRequests.summary(user, drawerId), 200)
                        .get("scan")
                        .asBoolean())
                .isTrue();
        assertThat(expectJson(DrawerRequests.summary(user, readId), 200)
                        .get("scan")
                        .asBoolean())
                .isFalse();
    }

    @Test
    @DisplayName(
            "STATS 11월 2일 09:00 KST 읽기 30분 + 11월 4일 21:00 KST 스캔 20분(문장 1개) → 읽은 시간 1800·횟수 1·읽은 날 1·연속 1·저녁 0, 문장 1개·책 2권은 셈")
    void statsSkipScanTime() {
        TestUser user = signUp();
        String readBook = DrawerRequests.addBook(user, "기록에 남는 책");
        String scanBook = DrawerRequests.addBook(user, "스캔만 한 책");
        // 11월 2일 09:00 KST(아침, 시계 START) 30분
        String readId = DrawerRequests.startWithBook(user, readBook);
        clock().advance(Duration.ofMinutes(30));
        expectJson(DrawerRequests.end(user, readId), 200);
        // 11월 4일 21:00 KST(저녁) 스캔 20분, 문장 1개
        clock().set(Instant.parse("2026-11-04T12:00:00Z"));
        user = refreshed(user);
        scanWithSentence(user, scanBook, Duration.ofMinutes(20));
        clock().set(Instant.parse("2026-11-20T00:00:00Z"));
        user = refreshed(user);

        JsonNode stats =
                expectJson(user.api().get().uri("/stats/monthly?month=2026-11").exchange(), 200);

        assertThat(stats.get("readSeconds").asLong()).isEqualTo(1800);
        assertThat(stats.get("sessionCount").asInt()).isEqualTo(1);
        assertThat(stats.get("readDays").asInt()).isEqualTo(1);
        assertThat(stats.get("longestStreak").asInt()).isEqualTo(1);
        JsonNode time = stats.get("timeOfDay");
        assertThat(List.of(
                        time.get("morning").asLong(),
                        time.get("afternoon").asLong(),
                        time.get("evening").asLong(),
                        time.get("night").asLong()))
                .containsExactly(1800L, 0L, 0L, 0L);
        JsonNode days = stats.get("days");
        assertThat(days.get(1).get("readSeconds").asLong()).isEqualTo(1800);
        assertThat(days.get(3).get("readSeconds").asLong()).isZero();
        assertThat(days.get(3).get("sentences").asInt()).isEqualTo(1);
        assertThat(stats.get("sentenceCount").asInt()).isEqualTo(1);
        assertThat(stats.get("bookCount").asInt()).isEqualTo(2);
        assertThat(stats.get("books").get(0).get("id").asString()).isEqualTo(scanBook);
        assertThat(stats.get("books").get(0).get("sentences").asInt()).isEqualTo(1);
    }

    @Test
    @DisplayName("STATS 10월에 스캔만 하고 11월에 읽음 → 11월 previousMonth null / 대조: 10월에 읽었으면 2026-10")
    void firstMonthSkipsScan() {
        clock().set(Instant.parse("2026-10-10T00:00:00Z"));
        TestUser scanner = signUp();
        TestUser reader = signUp();
        String scanBook = DrawerRequests.addBook(scanner, "10월 스캔 책");
        String scanId = expectJson(DrawerRequests.start(scanner, Map.of("bookId", scanBook, "scan", true)), 201)
                .get("id")
                .asString();
        expectJson(DrawerRequests.end(scanner, scanId), 200);
        String readerBook = DrawerRequests.addBook(reader, "10월 읽은 책");
        String octoberRead = DrawerRequests.startWithBook(reader, readerBook);
        expectJson(DrawerRequests.end(reader, octoberRead), 200);

        clock().set(Instant.parse("2026-11-03T00:00:00Z"));
        scanner = refreshed(scanner);
        reader = refreshed(reader);
        String novemberBook = DrawerRequests.addBook(scanner, "11월 읽은 책");
        expectJson(DrawerRequests.end(scanner, DrawerRequests.startWithBook(scanner, novemberBook)), 200);
        expectJson(DrawerRequests.end(reader, DrawerRequests.startWithBook(reader, readerBook)), 200);

        JsonNode scannerStats = expectJson(
                scanner.api().get().uri("/stats/monthly?month=2026-11").exchange(), 200);
        JsonNode readerStats = expectJson(
                reader.api().get().uri("/stats/monthly?month=2026-11").exchange(), 200);

        assertThat(scannerStats.get("previousMonth").isNull()).isTrue();
        assertThat(readerStats.get("previousMonth").asString()).isEqualTo("2026-10");
    }

    @Test
    @DisplayName("책 상세: 스캔 세션(문장 1개)은 sessions·sessionTotal에서 빠지고 highlightCount 1은 그대로 / 대조: 같은 책 읽기 세션은 든다")
    void bookDetailSkipsScan() {
        TestUser user = signUp();
        String bookId = DrawerRequests.addBook(user, "상세의 스캔 책");
        String scanId = scanWithSentence(user, bookId, Duration.ofMinutes(5));
        String readId = DrawerRequests.startWithBook(user, bookId);
        expectJson(DrawerRequests.end(user, readId), 200);

        JsonNode book = expectJson(DrawerRequests.book(user, bookId), 200);

        assertThat(book.get("sessionTotal").asInt()).isEqualTo(1);
        assertThat(book.get("sessions")).hasSize(1);
        assertThat(book.get("sessions").get(0).get("id").asString())
                .isEqualTo(readId)
                .isNotEqualTo(scanId);
        assertThat(book.get("highlightCount").asInt()).isEqualTo(1);
    }

    @Test
    @DisplayName(
            "GET /drawer pageCount: 서랍 51묶음(가장 오래된 것 2장, 나머지 1장씩) → items 50줄, pageCount 52(상한 밖 묶음까지) / 대조: 책을 고른 묶음 3장·남의 묶음은 빠지고 빈 서랍은 0")
    void drawerPageCountBeyondLimit() {
        TestUser user = signUp();
        assertThat(expectJson(DrawerRequests.drawer(user.api()), 200)
                        .get("pageCount")
                        .asInt())
                .isZero();
        String oldest = DrawerRequests.startWithoutBook(user);
        DrawerRequests.registerPhoto(user, oldest, 1);
        DrawerRequests.registerPhoto(user, oldest, 2);
        for (int i = 0; i < 50; i++) {
            clock().advance(Duration.ofSeconds(1));
            DrawerRequests.registerPhoto(user, DrawerRequests.startWithoutBook(user), 1);
        }
        String bookId = DrawerRequests.addBook(user, "고른 묶음의 책");
        String chosen = DrawerRequests.startWithoutBook(user);
        for (int shot = 1; shot <= 3; shot++) {
            DrawerRequests.registerPhoto(user, chosen, shot);
        }
        expectJson(DrawerRequests.chooseBook(user, chosen, bookId), 200);
        TestUser stranger = signUp();
        DrawerRequests.registerPhoto(stranger, DrawerRequests.startWithoutBook(stranger), 1);

        JsonNode drawer = expectJson(DrawerRequests.drawer(user.api()), 200);

        assertThat(drawer.get("items")).hasSize(50);
        assertThat(drawer.get("pageCount").asInt()).isEqualTo(52);
        assertThat(expectJson(DrawerRequests.drawer(stranger.api()), 200)
                        .get("pageCount")
                        .asInt())
                .isEqualTo(1);
    }

    /** 이 책으로 스캔 세션을 열어 사진 1장을 찍고 {@code length} 뒤 끝낸 다음, 첫 문장 하나를 남긴다. 세션 ID(se_…) */
    private String scanWithSentence(TestUser user, String bookId, Duration length) {
        String sessionId = expectJson(DrawerRequests.start(user, Map.of("bookId", bookId, "scan", true)), 201)
                .get("id")
                .asString();
        String photoId = DrawerRequests.registerPhoto(user, sessionId, 1);
        clock().advance(length);
        expectJson(DrawerRequests.end(user, sessionId), 200);
        new WorkerResults(dataSource).standardPhoto(photoId);
        expectJson(DrawerRequests.draft(user, sessionId, photoId, 0, 0), 200);
        expectJson(DrawerRequests.complete(user, sessionId), 200);
        return sessionId;
    }
}
