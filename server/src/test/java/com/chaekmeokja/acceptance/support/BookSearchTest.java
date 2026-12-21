package com.chaekmeokja.acceptance.support;

import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.springframework.boot.test.web.server.LocalServerPort;

/**
 * 책 찾기 인수 테스트의 바탕. 설정은 {@link AcceptanceTest}와 같아 컨텍스트가 늘지 않는다(가짜 카카오 주소와 키는 거기서 넣는다).
 * 503·429를 기대하는 요청은 {@link NoRetryApi}로 보내게 서버 주소만 알려 준다. 기본 클라이언트는 429·503에 {@code Retry-After}만큼
 * 기다렸다 다시 보낸다.
 */
public abstract class BookSearchTest extends AcceptanceTest {

    @LocalServerPort
    private int serverPort;

    @BeforeEach
    void useNoRetryServer() {
        NoRetryApi.useServer(serverPort);
    }

    @AfterEach
    void forgetNoRetryServer() {
        NoRetryApi.forget();
    }

    /** 서버가 부르는 가짜 카카오 */
    protected final FakeKakaoBooks kakao() {
        return FakeKakaoBooks.shared();
    }
}
