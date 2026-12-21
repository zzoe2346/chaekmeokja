package com.chaekmeokja;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.common.web.RequestIdFilter;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.slf4j.MDC;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.context.annotation.Import;
import org.springframework.test.context.ActiveProfiles;

/**
 * 운영 프로필의 지표 주소(application-ops.yml). 지표는 관리 포트에만 있고 Tunnel이 가리키는 API 포트에는 없다.
 * 관리 포트는 운영에서 8081이고, 여기서는 빈 포트(0)를 쓴다.
 */
// 새 컨텍스트라 연결 풀을 작게 둔다(컨텍스트마다 잡은 풀의 합이 테스트 DB 상한 100을 넘으면 뒤 테스트가 실패한다)
@SpringBootTest(
        webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties = {
            "management.server.port=0",
            "spring.datasource.hikari.maximum-pool-size=2",
            "spring.datasource.hikari.minimum-idle=0"
        })
@ActiveProfiles("ops")
@Import(TestcontainersConfiguration.class)
@ExtendWith(OutputCaptureExtension.class)
class OpsMetricsEndpointTest {

    private static final Logger log = LoggerFactory.getLogger(OpsMetricsEndpointTest.class);

    private final HttpClient http = HttpClient.newHttpClient();

    @Value("${local.server.port}")
    int apiPort;

    @Value("${local.management.port}")
    int managementPort;

    @Test
    @DisplayName("지표는 관리 포트에만 있고, API 포트에는 없다. 헬스 체크는 API 포트의 /healthz에 남는다")
    void prometheusOnlyOnManagementPort() throws Exception {
        assertThat(managementPort).isNotEqualTo(apiPort);

        assertThat(get(apiPort, "/actuator/prometheus").statusCode()).isEqualTo(404);
        assertThat(get(apiPort, "/actuator/health").statusCode()).isEqualTo(404);
        HttpResponse<String> health = get(apiPort, "/healthz");
        assertThat(health.statusCode()).isEqualTo(200);
        assertThat(health.body()).contains("UP");

        HttpResponse<String> metrics = get(managementPort, "/actuator/prometheus");
        assertThat(metrics.statusCode()).isEqualTo(200);
        assertThat(metrics.body()).contains("jvm_memory_used_bytes", "hikaricp_connections_pending");
    }

    @Test
    @DisplayName("요청 지표의 uri는 경로 템플릿이다: 실제 ID가 라벨에 들어가지 않는다. p95용 버킷이 있다")
    void requestMetricUsesUriTemplate() throws Exception {
        // 로그인이 필요한 경로라 401이지만, 지표는 남는다. 실제 ID 모양의 값을 넣어 본다
        get(apiPort, "/v1/books/bk_secretvalue123");
        get(apiPort, "/v1/no-such-path/bk_secretvalue456");

        String body = get(managementPort, "/actuator/prometheus").body();
        assertThat(body).contains("http_server_requests_seconds_bucket");
        assertThat(body).doesNotContain("secretvalue");
    }

    @Test
    @DisplayName("로그 한 줄에 MDC의 requestId가 찍힌다")
    void logLineHasRequestId(CapturedOutput output) {
        MDC.put(RequestIdFilter.MDC_KEY, "req-log-check-1");
        try {
            log.info("request id pattern check");
        } finally {
            MDC.remove(RequestIdFilter.MDC_KEY);
        }
        assertThat(output.getOut()).containsPattern("\\[req-log-check-1\\] .*request id pattern check");
    }

    private HttpResponse<String> get(int port, String path) throws IOException, InterruptedException {
        return http.send(
                HttpRequest.newBuilder(URI.create("http://localhost:" + port + path))
                        .GET()
                        .build(),
                HttpResponse.BodyHandlers.ofString());
    }
}
