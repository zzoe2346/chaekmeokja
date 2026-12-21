package com.chaekmeokja.common.openapi;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import java.io.File;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

/**
 * 운영에 문서 주소가 생기지 않는지 본다(위험: 데이터노출).
 */
class OpenApiExposureTest extends OpenApiDocs {

    @Test
    @DisplayName(
            "API-04 V20 runtimeClasspath → 문서 주소를 만드는 jar(org.springdoc, swagger-core, swagger-ui) 없음 / 대조: testRuntimeClasspath → springdoc-openapi-starter-webmvc-api 있음")
    void documentLibraryStaysOutOfProduction() throws IOException, InterruptedException {
        // JUnit은 운영 classpath를 볼 수 없어 Gradle에 묻는다.
        // swagger-annotations, jsonschema-module-swagger-2(anthropic-java가 끌어옴)는 주석·스키마 모듈이라 보지 않는다(V20)
        String runtime = dependencies("runtimeClasspath");
        String testRuntime = dependencies("testRuntimeClasspath");

        assertThat(runtime).as("runtimeClasspath 출력").contains("spring-boot-starter-webmvc");
        assertThat(documentServingJars(runtime))
                .as("runtimeClasspath의 문서 주소를 만드는 jar")
                .isEmpty();
        assertThat(testRuntime).contains("org.springdoc:springdoc-openapi-starter-webmvc-api");
    }

    @Test
    @DisplayName("API-04 V21 운영과 같은 설정으로 띄운 앱에 GET /v3/api-docs → 2xx가 아니다 / 대조: 문서 설정을 켠 앱 → 200")
    void productionHasNoDocumentEndpoint() {
        int productionPort = portOf(contextOf(ProductionLike.class));
        int status = rootClient(productionPort, accessToken())
                .get()
                .uri(DOCS_JSON)
                .exchange()
                .returnResult()
                .getStatus()
                .value();
        assertThat(status).as("운영 설정의 GET /v3/api-docs").isNotIn(200, 201, 202, 203, 204, 205, 206, 207, 208, 226);

        docsClient().get().uri(DOCS_JSON).exchange().expectStatus().isOk();
    }

    /** 의존성 트리에서 문서 주소를 만드는 jar 줄: group org.springdoc, io.swagger.core.v3:swagger-core*, 이름에 swagger-ui */
    private static List<String> documentServingJars(String tree) {
        return tree.lines()
                .filter(line -> line.contains("org.springdoc:")
                        || line.contains("io.swagger.core.v3:swagger-core")
                        || line.contains("swagger-ui"))
                .map(String::strip)
                .distinct()
                .toList();
    }

    private static String dependencies(String configuration) throws IOException, InterruptedException {
        Process process = new ProcessBuilder("./gradlew", "-q", "dependencies", "--configuration", configuration)
                .directory(new File("."))
                .redirectErrorStream(true)
                .start();
        byte[] output = process.getInputStream().readAllBytes();
        assertThat(process.waitFor(5, TimeUnit.MINUTES))
                .as("gradlew dependencies가 5분 안에 끝난다")
                .isTrue();
        String text = new String(output, StandardCharsets.UTF_8);
        assertThat(process.exitValue())
                .as("gradlew dependencies --configuration " + configuration + "\n" + text)
                .isZero();
        return text;
    }

    /**
     * V21의 운영 쪽: 문서 설정 없이 {@link AcceptanceTest} 그대로 띄운 앱(다른 인수 테스트와 같은 컨텍스트).
     * 테스트 메서드가 없어 JUnit이 돌리지 않는다. {@link #contextOf(Class)}로만 쓴다.
     */
    static class ProductionLike extends AcceptanceTest {}
}
