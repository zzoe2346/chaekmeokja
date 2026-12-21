package com.chaekmeokja.acceptance.drawer;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectHiddenFromOtherUser;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * 서랍에서 묶음 버리기({@code POST /sessions/{sessionId}/cancel}). 책 없는 세션은 끝난 뒤({@code reviewing})에도 지운다.
 */
class DrawerCancelTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("사진 2장인 책 없는 reviewing 세션을 취소 → 204, GET 404, 서랍에서 빠짐, 사진 행 0 / 남이 취소하면 404, 그대로 남음")
    void cancelReviewingBookLess() {
        TestUser owner = signUp();
        String sessionId = DrawerRequests.startWithoutBook(owner);
        List<String> photos = List.of(
                DrawerRequests.registerPhoto(owner, sessionId, 1), DrawerRequests.registerPhoto(owner, sessionId, 2));
        expectJson(DrawerRequests.end(owner, sessionId), 200);

        expectHiddenFromOtherUser(signUp(), c -> DrawerRequests.cancel(c, sessionId));
        assertThat(expectJson(DrawerRequests.drawer(owner.api()), 200).get("items"))
                .hasSize(1);

        DrawerRequests.cancel(owner.api(), sessionId).expectStatus().isNoContent();

        expectError(DrawerRequests.get(owner.api(), sessionId), 404, "NOT_FOUND");
        assertThat(expectJson(DrawerRequests.drawer(owner.api()), 200).get("items"))
                .isEmpty();
        assertThat(new DrawerRows(dataSource).photoRows(photos)).isZero();
    }

    @Test
    @DisplayName("대조: 책 있는 reviewing 세션을 취소 → 409 SESSION_CLOSED, 세션 그대로 / 책 없는 열린 세션 취소 → 204")
    void bookSessionStillNeedsOpen() {
        TestUser user = signUp();
        String bookSession = DrawerRequests.startWithBook(user, DrawerRequests.addBook(user, "끝낸 책"));
        DrawerRequests.registerPhoto(user, bookSession, 1);
        expectJson(DrawerRequests.end(user, bookSession), 200);

        expectError(DrawerRequests.cancel(user.api(), bookSession), 409, "SESSION_CLOSED");
        assertThat(expectJson(DrawerRequests.get(user.api(), bookSession), 200)
                        .get("status")
                        .asString())
                .isEqualTo("reviewing");

        String open = DrawerRequests.startWithoutBook(user);
        DrawerRequests.cancel(user.api(), open).expectStatus().isNoContent();
        expectError(DrawerRequests.get(user.api(), open), 404, "NOT_FOUND");
    }
}
