package com.chaekmeokja.photo.infra;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.PhotoStorageContainer;
import com.chaekmeokja.photo.application.PhotoStorage.PresignedUpload;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.Locale;
import java.util.UUID;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/**
 * 저장소 주소의 호스트에 대문자가 있어도 서명 주소가 열린다. iOS의 URLSession은 Host 헤더를 소문자로 보내므로,
 * 받은 주소의 호스트를 소문자로 바꿔 실제 SeaweedFS에 올리고 받아 본다.
 */
class S3PhotoStorageHostCaseTest {

    private static final Duration TTL = Duration.ofMinutes(5);

    private final HttpClient http = HttpClient.newHttpClient();

    private S3PhotoStorage storage;

    @BeforeEach
    void setUp() {
        URI endpoint = PhotoStorageContainer.endpointUri();
        // localhost → LOCALHOST. 맥 이름(…-MacBookAir.local)을 주소로 쓴 로컬 설정과 같은 모양
        URI upper = URI.create(endpoint.toString()
                .replace(endpoint.getHost(), endpoint.getHost().toUpperCase(Locale.ROOT)));
        storage = new S3PhotoStorage(new StorageProperties(
                upper,
                PhotoStorageContainer.REGION,
                PhotoStorageContainer.BUCKET,
                PhotoStorageContainer.ACCESS_KEY,
                PhotoStorageContainer.SECRET_KEY));
    }

    @AfterEach
    void tearDown() {
        storage.destroy();
    }

    @Test
    void 대문자_호스트로_설정해도_소문자_호스트로_올리고_받는다() throws Exception {
        String key = "photos/host-case-" + UUID.randomUUID() + ".jpg";
        byte[] body = "not-a-real-jpeg".getBytes(StandardCharsets.US_ASCII);

        PresignedUpload upload = storage.presignPut(key, "image/jpeg", body.length, TTL);
        HttpRequest.Builder put =
                HttpRequest.newBuilder(lowercased(upload.url())).PUT(HttpRequest.BodyPublishers.ofByteArray(body));
        upload.headers().forEach(put::header);
        assertThat(http.send(put.build(), HttpResponse.BodyHandlers.discarding())
                        .statusCode())
                .isEqualTo(200);

        URI get = storage.presignGet(key, TTL);
        HttpResponse<byte[]> response = http.send(
                HttpRequest.newBuilder(lowercased(get)).GET().build(), HttpResponse.BodyHandlers.ofByteArray());
        assertThat(response.statusCode()).isEqualTo(200);
        assertThat(response.body()).isEqualTo(body);
    }

    @Test
    void 호스트만_소문자로_바꾸고_나머지는_그대로_둔다() {
        assertThat(S3PhotoStorage.lowercaseHost(URI.create("http://My-Mac.Local:8333/base")))
                .isEqualTo(URI.create("http://my-mac.local:8333/base"));
        assertThat(S3PhotoStorage.lowercaseHost(URI.create("https://s3.ap-northeast-2.amazonaws.com")))
                .isEqualTo(URI.create("https://s3.ap-northeast-2.amazonaws.com"));
    }

    /** URLSession처럼 호스트만 소문자로 바꾼 주소. 서명 쿼리는 그대로 둔다 */
    private static URI lowercased(URI uri) {
        return URI.create(
                uri.toString().replaceFirst("//[^/:]+", "//" + uri.getHost().toLowerCase(Locale.ROOT)));
    }
}
