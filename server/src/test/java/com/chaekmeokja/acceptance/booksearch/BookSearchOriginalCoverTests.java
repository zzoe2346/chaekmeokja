package com.chaekmeokja.acceptance.booksearch;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.FakeKakaoBooks.document;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.BookSearchTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * 카카오 표지 썸네일(120×174) 안의 원본 주소({@code fname})를 꺼내 고화질 표지로 준다.
 */
class BookSearchOriginalCoverTests extends BookSearchTest {

    private static final String THUMB = "https://search1.kakaocdn.net/thumb/R120x174.q85/?fname=";

    @Test
    @DisplayName("썸네일 fname이 daumcdn 원본이면 → coverUrl은 https 원본 / 대조: fname 없음·다른 곳·주소 아닌 값은 썸네일 그대로")
    void usesOriginalCover() {
        TestUser user = signUp();
        kakao().answer(List.of(
                document(
                        "원본 있는 책",
                        List.of("저자"),
                        "출판사",
                        "9791162540640",
                        THUMB + "http%3A%2F%2Ft1.daumcdn.net%2Flbook%2Fimage%2F5580028%3Ftimestamp%3D20250807140137"),
                document(
                        "fname 없는 책",
                        List.of("저자"),
                        "출판사",
                        "9791162540641",
                        "https://search1.kakaocdn.net/thumb/R120x174/cover1.jpg"),
                document(
                        "다른 곳 책",
                        List.of("저자"),
                        "출판사",
                        "9791162540642",
                        THUMB + "http%3A%2F%2Fevil.example.com%2Fcover.jpg"),
                document("주소 아닌 값 책", List.of("저자"), "출판사", "9791162540643", THUMB + "not%20a%20url")));

        JsonNode items = expectJson(
                        user.api()
                                .get()
                                .uri(b -> b.path("/books/search")
                                        .queryParam("query", "책")
                                        .build())
                                .exchange(),
                        200)
                .get("items");

        assertThat(items.size()).isEqualTo(4);
        assertThat(items.get(0).get("coverUrl").asString())
                .isEqualTo("https://t1.daumcdn.net/lbook/image/5580028?timestamp=20250807140137");
        assertThat(items.get(1).get("coverUrl").asString())
                .isEqualTo("https://search1.kakaocdn.net/thumb/R120x174/cover1.jpg");
        assertThat(items.get(2).get("coverUrl").asString())
                .isEqualTo(THUMB + "http%3A%2F%2Fevil.example.com%2Fcover.jpg");
        assertThat(items.get(3).get("coverUrl").asString()).isEqualTo(THUMB + "not%20a%20url");
    }
}
