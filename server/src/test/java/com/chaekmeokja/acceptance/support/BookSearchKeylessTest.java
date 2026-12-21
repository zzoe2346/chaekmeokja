package com.chaekmeokja.acceptance.support;

import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.springframework.boot.test.web.server.LocalServerPort;

/**
 * 카카오 키 없이 띄운 서버의 책 찾기 테스트 바탕. 설정은 {@link ReminderSharedSettings}에 있다(키 빈 값). 설정을 더하지 않아 그 컨텍스트를
 * 함께 쓴다. 서버가 그래도 부르면 가짜 카카오에 기록이 남는다.
 */
public abstract class BookSearchKeylessTest extends ReminderSharedSettings {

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

    /** 서버가 부르면 안 되는 가짜 카카오 */
    protected final FakeKakaoBooks kakao() {
        return FakeKakaoBooks.shared();
    }
}
