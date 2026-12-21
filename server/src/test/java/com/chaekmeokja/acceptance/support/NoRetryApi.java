package com.chaekmeokja.acceptance.support;

import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * 503을 받아도 다시 보내지 않는 클라이언트. {@link AcceptanceTest}의 클라이언트는 클래스패스의 Apache HttpClient(AWS SDK가 가져온다)를
 * 써서, 503이면 POST도 1초 뒤 한 번 다시 보낸다. 그러면 테스트가 첫 응답(503)을 보지 못하고 서버도 두 번 불린다. 503을 기대하는
 * 테스트는 이 클라이언트로 부른다. 기다리지 않는 JDK HTTP 클라이언트를 쓴다.
 * <p>
 * 서버 주소는 {@link TextCorrectorTest}·{@link BookSearchTest}가 테스트마다 알려 준다. 알려 주지 않은 테스트에서는 사용자의 클라이언트를 그대로 쓴다.
 */
public final class NoRetryApi {

    private static volatile String baseUrl;

    private NoRetryApi() {}

    static void useServer(int port) {
        baseUrl = "http://localhost:" + port + "/v1";
    }

    static void forget() {
        baseUrl = null;
    }

    /** 이 사용자의 토큰을 붙인, 다시 보내지 않는 클라이언트 */
    public static RestTestClient of(TestUser user) {
        String base = baseUrl;
        if (base == null) {
            return user.api();
        }
        return RestTestClient.bindToServer(new JdkClientHttpRequestFactory())
                .baseUrl(base)
                .defaultHeader("Authorization", "Bearer " + user.accessToken())
                .build();
    }
}
