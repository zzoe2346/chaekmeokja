package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.OpenApiSchemas;
import java.util.ArrayList;
import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * P-CAP-01({@code thumbnailSeconds})은 결번이다. 서버 응답과 저장소 계약 문서에서 그 칸이 없어진다.
 * <p>
 * 대조군: 같은 {@code policies}에 {@code blurWarnBelow}, {@code maxPhotosPerSession}은 남아 있다. 응답이나 문서에서 칸을 못
 * 찾아서 통과하는 것이 아님을 본다. 두 OpenAPI 사본이 바이트가 같은지는 기존 문서 검사가 본다.
 */
class PCap01ThumbnailSecondsRemovedTest extends AcceptanceTest {

    @Test
    @DisplayName(
            "P-CAP-01 V13 GET /app-config → policies에 thumbnailSeconds 칸이 없고 openapi.yaml에도 없다. 대조군: blurWarnBelow, maxPhotosPerSession은 있다")
    void thumbnailSecondsRemoved() {
        JsonNode body = expectJson(api().get().uri("/app-config").exchange(), 200);
        JsonNode policies = body.get("policies");
        assertThat(policies.has("thumbnailSeconds")).isFalse();
        assertThat(policies.has("blurWarnBelow")).isTrue();
        assertThat(policies.has("maxPhotosPerSession")).isTrue();

        JsonNode documented =
                OpenApiSchemas.document().path("components").path("schemas").path("AppConfigResponsePolicies");
        assertThat(documented.path("properties").has("thumbnailSeconds")).isFalse();
        assertThat(documented.path("properties").has("blurWarnBelow")).isTrue();
        assertThat(documented.path("properties").has("maxPhotosPerSession")).isTrue();
        List<String> required = new ArrayList<>();
        documented.path("required").forEach(name -> required.add(name.asString()));
        assertThat(required).doesNotContain("thumbnailSeconds");
        assertThat(required).contains("maxPhotosPerSession");
        assertThat(OpenApiSchemas.validate("AppConfigResponse", body)).isEmpty();
    }
}
