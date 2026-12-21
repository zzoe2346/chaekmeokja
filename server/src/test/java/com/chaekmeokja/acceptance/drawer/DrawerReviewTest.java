package com.chaekmeokja.acceptance.drawer;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * 책 없는 세션의 되짚어 보기. 조회·사진 등록·분석·임시 저장은 되고, 문장을 남기는 완료는 책을 고른 뒤에만 된다.
 */
class DrawerReviewTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "책 없는 reviewing 세션(분석 끝난 사진 1장): GET review 200, 임시 저장 200, 완료 → 409 SESSION_NO_BOOK, 문장 행 0, status reviewing 그대로 / 책을 고른 뒤 → 다시 저장하지 않고 완료 200, 문장 행의 책은 고른 책")
    void sentencesNeedBook() {
        TestUser user = signUp();
        DrawerRows rows = new DrawerRows(dataSource);
        String sessionId = DrawerRequests.startWithoutBook(user);
        String photoId = DrawerRequests.registerPhoto(user, sessionId, 1);
        expectJson(DrawerRequests.end(user, sessionId), 200);
        new WorkerResults(dataSource).standardPhoto(photoId);

        expectJson(DrawerRequests.review(user, sessionId), 200);
        expectJson(DrawerRequests.draft(user, sessionId, photoId, 0, 0), 200);
        expectError(DrawerRequests.complete(user, sessionId), 409, "SESSION_NO_BOOK");
        assertThat(rows.highlightCount(sessionId)).isZero();
        assertThat(expectJson(DrawerRequests.get(user.api(), sessionId), 200)
                        .get("status")
                        .asString())
                .isEqualTo("reviewing");

        String bookId = DrawerRequests.addBook(user, "나중에 고른 책");
        expectJson(DrawerRequests.chooseBook(user, sessionId, bookId), 200);
        expectJson(DrawerRequests.complete(user, sessionId), 200);

        assertThat(rows.highlightBookIds(sessionId)).isNotEmpty().containsOnly(bookId);
        assertThat(expectJson(DrawerRequests.get(user.api(), sessionId), 200)
                        .get("status")
                        .asString())
                .isEqualTo("done");
    }
}
