package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import com.chaekmeokja.acceptance.support.TestUser;
import tools.jackson.databind.JsonNode;

/**
 * 사진 테스트의 확인에 쓰는 서재 요청.
 * 다른 패키지의 같은 이름 도우미는 package-private이라 필요한 만큼 따로 둔다.
 */
final class LibraryRequests {

    private LibraryRequests() {}

    /** {@code GET /library}의 본문(200) */
    static JsonNode library(TestUser user) {
        return expectJson(user.api().get().uri("/library").exchange(), 200);
    }
}
